package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"os/exec"
	"strings"
	"time"
)

type workerClient struct {
	cmd    *exec.Cmd
	input  io.WriteCloser
	events chan Event
	done   chan struct{}
}

// Do not inherit developer overrides that could retarget the device backend,
// turn on its autonomous agent or select a network usbmux endpoint.
func workerEnvironment(environ []string) []string {
	result := []string{}
	for _, entry := range environ {
		key := strings.ToUpper(strings.SplitN(entry, "=", 2)[0])
		if key == "UDID" || key == "USBMUXD_SOCKET_ADDRESS" || key == "ENABLE_GO_IOS_AGENT" || strings.HasPrefix(key, "GO_IOS_") {
			continue
		}
		result = append(result, entry)
	}
	return result
}

func startWorker(mode, id, root string, backend ...string) (*workerClient, error) {
	executable, err := os.Executable()
	if err != nil {
		return nil, err
	}
	args := []string{"--worker", mode, "--device", id, "--data-dir", root}
	if len(backend) > 0 {
		args = append(args, "--backend", backend[0])
	}
	cmd := exec.Command(executable, args...)
	configureWorkerWindow(cmd)
	cmd.Env = workerEnvironment(os.Environ())
	cmd.Stderr = io.Discard
	input, err := cmd.StdinPipe()
	if err != nil {
		return nil, err
	}
	output, err := cmd.StdoutPipe()
	if err != nil {
		input.Close()
		return nil, err
	}
	if err = cmd.Start(); err != nil {
		input.Close()
		output.Close()
		return nil, err
	}
	client := &workerClient{cmd: cmd, input: input, events: make(chan Event, 16), done: make(chan struct{})}
	go func() {
		defer close(client.done)
		scanner := bufio.NewScanner(output)
		scanner.Buffer(make([]byte, 4096), 1024*1024)
		for scanner.Scan() {
			var event Event
			if json.Unmarshal(scanner.Bytes(), &event) != nil {
				continue
			}
			client.events <- event
		}
		_ = cmd.Wait()
		close(client.events)
	}()
	return client, nil
}

func (c *workerClient) send(request Request) error { return json.NewEncoder(c.input).Encode(request) }

func (c *workerClient) wait(ctx context.Context, kind string, timeout time.Duration, record func(Event)) (Event, error) {
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	for {
		select {
		case <-ctx.Done():
			return Event{}, errors.New("operation_interrupted")
		case <-timer.C:
			return Event{}, errors.New("device_timeout")
		case event, ok := <-c.events:
			if !ok {
				return Event{}, errors.New("worker_exited")
			}
			record(event)
			if event.Type == "error" {
				return event, errors.New(event.Code)
			}
			if event.Type == kind {
				return event, nil
			}
		}
	}
}

func (c *workerClient) close() {
	if c == nil {
		return
	}
	_ = c.input.Close() // EOF asks the worker to clear its location and close its tunnel.
	select {
	case <-c.done:
	case <-time.After(4 * time.Second):
		_ = c.cmd.Process.Kill()
		<-c.done
	}
}
