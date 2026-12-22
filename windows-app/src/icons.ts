const paths:Record<string,string>={
chevron:'<path d="m6 9 6 6 6-6"/>',check:'<path d="m5 12 4 4 10-10"/>',
minimize:'<path d="M5 12h14"/>',maximize:'<rect x="5" y="5" width="14" height="14"/>',restore:'<path d="M8 8V5h11v11h-3M5 8h11v11H5Z"/>',
route:'<circle cx="5" cy="5" r="2"/><circle cx="19" cy="19" r="2"/><path d="M5 7C5 12 7 12 12 12S19 12 19 17"/>',
location:'<circle cx="12" cy="12" r="6.5"/><circle cx="12" cy="12" r="2"/><path d="M12 2v3.5m6.5 6.5H22M12 18.5V22M2 12h3.5"/>',
environment:'<path d="M8 3.5H5.5a2 2 0 0 0-2 2V8m12.5-4.5h2.5a2 2 0 0 1 2 2V8m0 8v2.5a2 2 0 0 1-2 2H16m-8 0H5.5a2 2 0 0 1-2-2V16m4-4 3 3 6-6"/>',
logs:'<path d="M5 4v16m5-15h10M10 12h7m-7 7h10"/>',add:'<path d="M12 4v16M4 12h16"/>',
refresh:'<path d="M19 7A8.5 8.5 0 1 0 19 18M19 3v4h-4"/>',play:'<path d="m8 4.5 11 7.5L8 19.5Z"/>',
stop:'<rect x="5" y="5" width="14" height="14" rx="2"/>',device:'<rect x="6" y="2.5" width="12" height="19" rx="2.5"/><path d="M10 5h4m-3.5 13.7h3"/>',
more:'<circle cx="5" cy="12" r=".8"/><circle cx="12" cy="12" r=".8"/><circle cx="19" cy="12" r=".8"/>',
close:'<path d="m6 6 12 12M18 6 6 18"/>',export:'<path d="M4 15v4h16v-4m-8 0V3M7 8l5-5 5 5"/>',reset:'<path d="M5.2 7.2a8.5 8.5 0 1 1-.7 9.3M5.2 2.8v4.4h4.4"/>',
help:'<circle cx="12" cy="12" r="9"/><path d="M9 8c0-4 6-4 6 0 0 3-3 2-3 5v1"/><circle cx="12" cy="17.5" r=".6"/>'};
export function icon(name:string):string{return `<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[name]??paths.route}</svg>`}
