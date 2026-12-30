const host = document.createElement("div");
host.style.cssText = "position:fixed;right:16px;bottom:16px;z-index:2147483647;";
const shadow = host.attachShadow({ mode: "closed" });
shadow.innerHTML = `
  <style>
    * { box-sizing: border-box; font: 13px/1.4 Arial, sans-serif; }
    main { width: 260px; padding: 12px; color: #f1f1f1; background: #181818; border: 1px solid #3d3d3d; border-radius: 10px; box-shadow: 0 4px 20px #0008; }
    header { display:flex; align-items:center; justify-content:space-between; margin-bottom:10px; font-size:15px; font-weight:700; }
    .controls { display:flex; gap:8px; }
    select, button { min-height:32px; border:1px solid #3d3d3d; border-radius:5px; color:#f1f1f1; background:#272727; }
    select { width:105px; padding:0 6px; }
    button { flex:1; cursor:pointer; font-weight:600; background:#c00; border-color:#c00; }
    button:hover { background:#e00; }
    button:disabled { cursor:default; opacity:.6; }
    #status { margin-top:9px; max-height:82px; overflow:auto; color:#b9b9b9; overflow-wrap:anywhere; white-space:pre-wrap; }
    #file { display:block; margin-top:6px; color:#8ab4f8; overflow-wrap:anywhere; }
  </style>
  <main>
    <header><span>yt-dlp</span><span id="state">Ready</span></header>
    <div class="controls">
      <select id="mode" aria-label="Download format">
        <option value="video">Video (MP4)</option>
        <option value="audio">Audio (MP3)</option>
      </select>
      <button id="download">Download</button>
    </div>
    <div id="status">Downloads are saved to ~/Downloads/YouTube</div>
    <span id="file"></span>
  </main>
`;
document.documentElement.appendChild(host);

const button = shadow.querySelector("#download");
const mode = shadow.querySelector("#mode");
const state = shadow.querySelector("#state");
const status = shadow.querySelector("#status");
const file = shadow.querySelector("#file");
let currentJob = null;
let cancelRequested = false;

function videoId(url = location.href) {
  try {
    const parsed = new URL(url);
    if (parsed.hostname === "youtu.be") return parsed.pathname.slice(1).split("/")[0];
    if (parsed.pathname === "/watch") return parsed.searchParams.get("v");
    return parsed.pathname.match(/^\/(?:shorts|embed)\/([\w-]{11})/)?.[1] || null;
  } catch {
    return null;
  }
}

function render(job) {
  currentJob = job;
  cancelRequested = false;
  const running = job.state === "running" || job.state === "cancelling";
  state.textContent = { running: "Downloading", cancelling: "Cancelling", finished: "Finished", failed: "Failed", cancelled: "Cancelled" }[job.state] || job.state;
  status.textContent = job.progress || job.error || job.state;
  file.textContent = job.file || "";
  button.textContent = running ? "Cancel" : "Download";
  button.disabled = job.state === "cancelling";
}

button.addEventListener("click", () => {
  if (currentJob && ["running", "cancelling"].includes(currentJob.state)) {
    if (cancelRequested) return;
    cancelRequested = true;
    port.postMessage({ type: "cancel", id: currentJob.id });
    return;
  }

  if (!videoId()) {
    state.textContent = "No video";
    status.textContent = "Open a YouTube video, Short, or livestream first.";
    return;
  }

  cancelRequested = false;
  state.textContent = "Starting";
  status.textContent = "Contacting yt-dlp…";
  file.textContent = "";
  button.disabled = false;
  currentJob = { id: crypto.randomUUID(), url: location.href, mode: mode.value, state: "running" };
  port.postMessage({ type: "start", id: currentJob.id, url: currentJob.url, mode: currentJob.mode });
});

const port = chrome.runtime.connect({ name: "youtube-dlp" });
port.onMessage.addListener((message) => {
  if (message.type === "snapshot") {
    const job = message.jobs.find((job) => videoId(job.url) === videoId());
    if (job) render(job);
    return;
  }
  if (message.type === "host-error") {
    currentJob = null;
    state.textContent = "Host error";
    status.textContent = message.error;
    button.textContent = "Download";
    button.disabled = false;
    return;
  }
  if (message.job && (message.job.id === currentJob?.id || videoId(message.job.url) === videoId())) {
    render(message.job);
  }
});
port.onDisconnect.addListener(() => {
  state.textContent = "Disconnected";
  status.textContent = chrome.runtime.lastError?.message || "Extension worker disconnected";
});
