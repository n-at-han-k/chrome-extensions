const pagePorts = new Set();
let nativePort;

function broadcast(message) {
  for (const port of pagePorts) {
    try {
      port.postMessage(message);
    } catch {
      pagePorts.delete(port);
    }
  }
}

function connectNative() {
  nativePort = chrome.runtime.connectNative("com.nathan.youtube_dlp");
  nativePort.onMessage.addListener(broadcast);
  nativePort.onDisconnect.addListener(() => {
    const error = chrome.runtime.lastError?.message || "Native host disconnected";
    broadcast({ type: "host-error", error });
    nativePort = null;
    setTimeout(connectNative, 1000);
  });
}

chrome.runtime.onConnect.addListener((port) => {
  if (port.name !== "youtube-dlp") return;
  pagePorts.add(port);
  port.onMessage.addListener((message) => {
    if (nativePort) nativePort.postMessage(message);
  });
  port.onDisconnect.addListener(() => pagePorts.delete(port));
  if (nativePort) nativePort.postMessage({ type: "list" });
});

connectNative();
