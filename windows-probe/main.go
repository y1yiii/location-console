package main

import (
	"bufio"
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"os"
	"os/signal"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

type app struct {
	root         string
	ctx          context.Context
	input        <-chan string
	report       Report
	selected     *Device
	pending      *Session
	invalidState bool
	client       *workerClient
	status       string
	backend      string
}

func message(code string) string {
	switch code {
	case "unlock_or_trust":
		return "请解锁 iPhone，在手机上信任这台电脑，再重试。"
	case "developer_service_unavailable":
		return "开发服务不可用：确认开发者模式已开启，使用 8 准备开发组件后重试。"
	case "developer_mode_required":
		return "请先在 iPhone 设置中启用开发者模式并按手机提示重新启动，再准备组件。"
	case "recovery_required":
		return "请先连接原手机并停止清除上一会话，成功后再开始新的测试。"
	case "session_save_failed":
		return "恢复记录未能保存，本次没有发送定位请求。请检查数据目录权限。"
	case "session_remove_failed":
		return "清除命令成功，但恢复记录未能移除。请检查数据目录权限后再次清除。"
	case "ios_version_unsupported":
		return "第一轮工具仅尝试 iOS 17.5 及以上版本的 USB 用户态连接。"
	case "device_connection_unavailable":
		return "设备连接不可用：检查数据线、手机信任和 Apple 设备支持组件。"
	case "no_usb_device":
		return "Apple 设备服务没有列出 USB 手机。请先安装并打开 Apple Devices，确认它能识别 iPhone，再重新插线检查。"
	case "device_info_unavailable":
		return "已经发现 USB 设备，但无法读取手机信息。请解锁手机、确认信任，并检查 Apple Devices 是否能识别。"
	case "unknown_device_transport":
		return "发现设备，但连接类型未能确认；请导出报告，不会自动改用无线连接。"
	case "no_compatible_iphone":
		return "已完成设备检查，但没有确认可用的 USB iPhone；请导出报告查看读取阶段。"
	case "device_disconnected":
		return "读取设备时连接被关闭。请保持手机解锁，重新插线并确认信任后重试。"
	case "native_location_rejected":
		return "手机拒绝了原生 CoreDevice 定位请求。请导出报告；工具不会自动改用 DVT 来掩盖差异。"
	case "native_location_reply_unrecognized":
		return "原生定位服务回复未能确认，请停止并清除后导出报告。"
	case "device_timeout":
		return "设备操作超时；若曾发送定位，请保留恢复记录并使用停止清除。"
	case "operation_interrupted":
		return "操作已中断；设备状态可能尚未确认。"
	default:
		return "操作未完成；请导出诊断报告，并在手机上确认当前状态。"
	}
}

func safeLabel(value, pattern string) string {
	if regexp.MustCompile(pattern).MatchString(value) {
		return value
	}
	return "unknown"
}

func (a *app) record(event Event) {
	at := event.At
	if at.IsZero() {
		at = time.Now().UTC()
	}
	add := func(action, result, code string, stats *PlaybackStats) {
		a.report.Records = append(a.report.Records, Record{At: at, Action: action, Result: result, Code: code, Stats: stats})
	}
	if d := event.Discovery; d != nil {
		result := "enumerated"
		if !d.Enumerated {
			result = "enumeration_failed"
		}
		if d.InfoFailures > 0 {
			result = "device_info_failed"
		}
		a.report.Records = append(a.report.Records, Record{At: at, Action: "discovery", Result: result, Code: event.Code, Discovery: d})
	}
	switch event.Type {
	case "error":
		a.status = "设备检查未通过"
		if a.pending != nil {
			a.status = "定位状态未确认"
		}
		var stats *PlaybackStats
		if event.Stats.Samples > 0 {
			stats = &event.Stats
		}
		add("device", "error", event.Code, stats)
	case "accepted":
		a.status = "请求已接受；手机效果需另行观察"
		add("location", "accepted", "", nil)
	case "completed":
		a.status = "计划回放已结束，仍需停止清除"
		if a.backend == "coredevice" {
			a.status = "计划回放已结束，正在自动清除"
		}
		add("route", "planned_complete", "", &event.Stats)
	case "cleared":
		add("clear", "command_succeeded", "", &event.Stats)
		if err := a.retireClearedSession(); err != nil {
			add("recovery", "error", "session_remove_failed", nil)
			a.status = message("session_remove_failed")
		}
	case "ready":
		a.status = "开发连接已建立"
		add("connect", "ready", "", nil)
	}
}

// Retire recovery only after a confirmed clear, including unsolicited auto-clear.
func (a *app) retireClearedSession() error {
	if err := os.Remove(filepath.Join(a.root, "session.json")); err != nil && !os.IsNotExist(err) {
		return errors.New("session_remove_failed")
	}
	a.pending = nil
	a.invalidState = false
	a.report.RecoveryPending = false
	a.status = "清除命令成功；请在手机确认真实位置已恢复"
	return nil
}

func (a *app) line(prompt string) (string, error) {
	fmt.Print(prompt)
	select {
	case <-a.ctx.Done():
		return "", io.EOF
	case line, ok := <-a.input:
		if !ok {
			return "", io.EOF
		}
		return strings.TrimSpace(line), nil
	}
}

func (a *app) discover(ctx context.Context) ([]Device, error) {
	a.report.DeviceCount = nil // A failed check is unknown, not zero attached phones.
	a.report.HostSupport = hostSupport()
	// Service-name lookup is supporting evidence only. Successful USB discovery
	// must not be contradicted by an installation warning from that lookup.
	c, err := startWorker("scan", "", a.root)
	if err != nil {
		return nil, err
	}
	defer c.close()
	event, err := c.wait(ctx, "devices", 15*time.Second, a.record)
	if err != nil {
		return nil, err
	}
	count := len(event.Devices)
	a.report.DeviceCount = &count
	if d := event.Discovery; d != nil {
		fmt.Printf("设备检查：服务条目 %d，USB %d，无线 %d，信息读取失败 %d，可用 iPhone %d。\n", d.RawEntries, d.USBEntries, d.NetworkEntries, d.InfoFailures, d.ReadyIPhones)
		if len(event.Devices) == 0 {
			return nil, errors.New(discoveryProblem(d))
		}
	}
	return event.Devices, nil
}

func (a *app) choose() error {
	devices, err := a.discover(a.ctx)
	if err != nil {
		return err
	}
	if len(devices) == 0 {
		return errors.New("device_connection_unavailable")
	}
	if a.pending != nil {
		for _, d := range devices {
			if d.ID == a.pending.DeviceID {
				return a.selectDevice(d)
			}
		}
		return errors.New("device_connection_unavailable")
	}
	for i, d := range devices {
		fmt.Printf("%d. %s · iOS %s\n", i+1, safeLabel(d.Model, `^iPhone[0-9,]{1,20}$`), safeLabel(d.Version, `^[0-9.]{1,25}$`))
	}
	index := 1
	if len(devices) > 1 {
		value, err := a.line("选择手机编号：")
		if err != nil {
			return err
		}
		if _, err = fmt.Sscanf(value, "%d", &index); err != nil || index < 1 || index > len(devices) {
			return errors.New("invalid_selection")
		}
	}
	return a.selectDevice(devices[index-1])
}

func (a *app) selectDevice(device Device) error {
	if a.pending != nil && device.ID != a.pending.DeviceID {
		return errors.New("recovery_required")
	}
	// A worker is bound to one phone. Never reuse it after changing the visible
	// selection, or the recovery marker could name a different physical device.
	if a.client != nil && (a.selected == nil || device.ID != a.selected.ID) {
		a.client.close()
		a.client = nil
	}
	a.selected = &device
	return nil
}

func (a *app) prepareImage() error {
	if a.pending != nil || a.invalidState {
		return errors.New("recovery_required")
	}
	if a.client != nil {
		a.client.close()
		a.client = nil
	}
	if a.selected == nil {
		if err := a.choose(); err != nil {
			return err
		}
	}
	fmt.Println("此操作会下载并挂载匹配的开发镜像，可能耗时和占用磁盘；不会开启定位。")
	answer, err := a.line("确认准备请输入 PREPARE，其他输入取消：")
	if err != nil {
		return err
	}
	if answer != "PREPARE" {
		return nil
	}
	c, err := startWorker("prepare-image", a.selected.ID, a.root)
	if err != nil {
		return err
	}
	defer c.close()
	_, err = c.wait(a.ctx, "image_ready", 8*time.Minute, a.record)
	if err == nil {
		a.report.add("developer_image", "ready", "", nil)
		fmt.Println("开发组件已就绪，请使用 2 重新建立开发连接。")
	}
	return err
}

func (a *app) connect(ctx context.Context) error {
	if a.client != nil {
		return nil
	}
	if a.selected == nil {
		if err := a.choose(); err != nil {
			return err
		}
	}
	a.report.Model = safeLabel(a.selected.Model, `^iPhone[0-9,]{1,20}$`)
	a.report.IOS = safeLabel(a.selected.Version, `^[0-9.]{1,25}$`)
	fmt.Println("正在建立开发连接，请保持 iPhone 解锁…")
	c, err := startWorker("connect", a.selected.ID, a.root, a.backend)
	if err != nil {
		return err
	}
	if _, err = c.wait(ctx, "ready", 60*time.Second, a.record); err != nil {
		c.close()
		return err
	}
	a.client = c
	return nil
}

func (a *app) start(kind string) error {
	if a.pending != nil || a.invalidState {
		return errors.New("recovery_required")
	}
	if err := a.connect(a.ctx); err != nil {
		return err
	}
	fmt.Println("测试会改变 iPhone 的模拟位置。请先在手机打开定位诊断 App。")
	fmt.Println("合成路线为 300 米 / 120 秒；固定位置使用同一路线的起点。")
	answer, err := a.line("输入 START 开始，其他输入取消：")
	if err != nil {
		return err
	}
	if answer != "START" {
		return nil
	}
	session := Session{Schema: 1, DeviceID: a.selected.ID, Kind: kind, Backend: a.backend, RequestedAt: time.Now().UTC()}
	// Persist before dispatch, so a crash or failed first response cannot lose
	// the device that may still require recovery.
	if err := saveSession(a.root, session); err != nil {
		return errors.New("session_save_failed")
	}
	a.pending = &session
	a.report.RecoveryPending = true
	request := Request{Action: "point"}
	if kind == "route" {
		request = Request{Action: "play", Seconds: 120}
	}
	if err := a.client.send(request); err != nil {
		return errors.New("worker_exited")
	}
	_, err = a.client.wait(a.ctx, "accepted", 15*time.Second, a.record)
	return err
}

func (a *app) clear(ctx context.Context) error {
	if err := a.connect(ctx); err != nil {
		return err
	}
	if err := a.client.send(Request{Action: "clear"}); err != nil {
		return errors.New("worker_exited")
	}
	_, err := a.client.wait(ctx, "cleared", 15*time.Second, a.record)
	a.client.close()
	a.client = nil
	if err != nil {
		return err
	}
	if a.pending != nil || a.invalidState {
		return errors.New("session_remove_failed")
	}
	fmt.Println(a.status)
	return nil
}

func (a *app) drain() {
	if a.client == nil {
		return
	}
	for {
		select {
		case event, ok := <-a.client.events:
			if !ok {
				a.client.close()
				a.client = nil
				if a.pending != nil || a.invalidState {
					a.status = "连接已结束；若有恢复记录，请重新连接并清除"
				}
				return
			}
			a.record(event)
			if event.Type == "error" {
				fmt.Println(message(event.Code))
				a.client.close()
				a.client = nil
				return
			}
		default:
			return
		}
	}
}

func (a *app) export() error {
	a.report.RecoveryPending = a.pending != nil || a.invalidState
	path, err := a.report.export(a.root)
	if err == nil {
		fmt.Println("诊断报告：", path)
	}
	return err
}

func (a *app) run() {
	fmt.Printf("Bifrost Windows 验证工具 %s · %s\n", probeVersion, backendVersion)
	fmt.Println("当前后端：", a.backend)
	fmt.Println("此版仅用于设备能力验证。报告不会测量手机的实际速度或真实位置恢复。")
	if a.pending != nil || a.invalidState {
		fmt.Println("检测到未清除/无法读取的恢复记录。请连接原手机，使用 5 停止并清除。")
	}
	for {
		a.drain()
		fmt.Println("\n当前：", a.status)
		if a.pending != nil || a.invalidState {
			fmt.Println("存在需要清除的定位会话。")
		}
		fmt.Println("1 检查 USB 设备  2 建立开发连接  3 固定位置\n4 回放合成路线   5 停止并清除    6 导出报告\n7 导出 Mac 对照 GPX  8 准备开发组件\n0 清除并退出")
		choice, err := a.line("选择：")
		// Auto-clear can finish while the console is waiting for menu input.
		// Consume it before exporting a report or starting another session.
		a.drain()
		if err != nil || choice == "0" {
			break
		}
		switch choice {
		case "1":
			err = a.choose()
		case "2":
			err = a.connect(a.ctx)
		case "3":
			err = a.start("point")
		case "4":
			err = a.start("route")
		case "5":
			err = a.clear(a.ctx)
		case "6":
			err = a.export()
		case "7":
			path := filepath.Join(a.root, "Bifrost-synthetic-300m-120s.gpx")
			err = writeAtomic(path, syntheticGPX())
			if err == nil {
				fmt.Println("Mac 对照 GPX：", path, "；在 Bifrost 设置耗时 2:00。")
			}
		case "8":
			err = a.prepareImage()
		default:
			fmt.Println("请输入菜单编号。")
		}
		if err != nil {
			code := err.Error()
			// Only our own fixed codes are allowed in diagnostics.
			if !regexp.MustCompile(`^[a-z_]{1,60}$`).MatchString(code) {
				code = "local_operation_failed"
			}
			a.report.add("menu_"+safeLabel(choice, `^[1-8]$`), "error", code, nil)
			fmt.Printf("%s (%s)\n", message(code), code)
			if a.client != nil && choice != "6" && choice != "7" {
				a.client.close()
				a.client = nil
			}
		}
	}
	if a.pending != nil || a.invalidState {
		fmt.Println("正在尝试停止并清除…")
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		if err := a.clear(ctx); err != nil {
			fmt.Println("未能确认清除。恢复记录已保留；请重开工具清除，并在手机核对。")
		}
		cancel()
	}
	a.client.close()
	if err := a.export(); err != nil {
		fmt.Println("诊断报告未能写入，请检查数据目录权限。")
	}
}

func main() {
	worker := flag.String("worker", "", "internal worker")
	device := flag.String("device", "", "internal device identifier")
	root := flag.String("data-dir", "", "private data directory")
	diagnose := flag.Bool("diagnose", false, "read-only USB diagnosis, then export a report")
	selfTest := flag.Bool("self-test", false, "offline self-check; never accesses devices")
	version := flag.Bool("version", false, "print version")
	desktop := flag.Bool("desktop", false, "private desktop IPC over stdin/stdout")
	backend := flag.String("backend", "dvt", "dvt or coredevice (experimental native route with speed)")
	flag.Parse()
	if *backend != "dvt" && *backend != "coredevice" {
		fmt.Println("未知后端，仅支持 dvt / coredevice。")
		os.Exit(1)
	}
	if *version {
		fmt.Printf("BifrostProbe %s (%s) / %s\n", probeVersion, buildCommit, backendVersion)
		return
	}
	if *selfTest {
		if !syntheticPoint(0).valid() || !syntheticPoint(1).valid() {
			os.Exit(1)
		}
		fmt.Println("Offline self-check passed. No device command sent.")
		return
	}
	if *root == "" {
		config, err := os.UserConfigDir()
		if err != nil {
			fmt.Println("无法确定本机数据目录。")
			os.Exit(1)
		}
		*root = filepath.Join(config, "BifrostProbe")
	}
	if *worker != "" {
		os.Exit(runWorker(*worker, *device, *root, *backend))
	}
	lock, err := net.Listen("tcp4", "127.0.0.1:48186")
	if err != nil {
		fmt.Println("验证工具已在运行，或本地端口 48186 不可用。请关闭旧窗口后重试。")
		os.Exit(1)
	}
	defer lock.Close()
	if *desktop {
		runDesktop(*root)
		return
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	lines := make(chan string)
	go func() {
		defer close(lines)
		scanner := bufio.NewScanner(os.Stdin)
		for scanner.Scan() {
			select {
			case lines <- scanner.Text():
			case <-ctx.Done():
				return
			}
		}
	}()
	a := &app{root: *root, ctx: ctx, input: lines, report: newReport(), status: "尚未连接", backend: *backend}
	a.pending, err = loadSession(*root)
	a.invalidState = err != nil
	a.backend = sessionBackend(a.backend, a.pending)
	a.report.Backend = backendVersion + " / " + a.backend
	if *diagnose {
		devices, err := a.discover(ctx)
		if err != nil {
			code := err.Error()
			if !regexp.MustCompile(`^[a-z_]{1,60}$`).MatchString(code) {
				code = "local_operation_failed"
			}
			a.report.add("diagnose", "error", code, nil)
			fmt.Println(message(err.Error()))
		} else {
			fmt.Printf("发现 %d 台 USB iPhone。\n", len(devices))
		}
		if err := a.export(); err != nil {
			fmt.Println("报告写入失败。")
			os.Exit(1)
		}
		return
	}
	a.run()
}
