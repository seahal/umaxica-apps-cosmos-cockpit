const SESSION_CHANGE_CHANNEL = "umaxica-base-app-session-change";
const SESSION_CHANGE_META = 'meta[name="base-app-session-change"]';

function isSessionChangeKind(value: unknown): value is "rotated" | "signed_out" {
  return value === "rotated" || value === "signed_out";
}

function isSessionChange(value: unknown) {
  return (
    typeof value === "object" &&
    value !== null &&
    "kind" in value &&
    isSessionChangeKind(value.kind) &&
    "timestamp" in value &&
    typeof value.timestamp === "number" &&
    Number.isSafeInteger(value.timestamp) &&
    value.timestamp > 0
  );
}

function openBroadcastChannel() {
  try {
    return new BroadcastChannel(SESSION_CHANGE_CHANNEL);
  } catch {
    return null;
  }
}

function publishSessionChange(channel: BroadcastChannel | null, kind: "rotated" | "signed_out") {
  const message = { kind, timestamp: Date.now() };
  if (channel) {
    try {
      // oxlint-disable-next-line unicorn/require-post-message-target-origin -- BroadcastChannel is same-origin by design.
      channel.postMessage(message);
      return;
    } catch {
      // Try the storage event when the channel cannot send.
    }
  }

  try {
    window.localStorage.setItem(SESSION_CHANGE_CHANNEL, JSON.stringify(message));
    window.localStorage.removeItem(SESSION_CHANGE_CHANNEL);
  } catch {
    // Server-side revocation still applies when the browser blocks client-side messaging.
  }
}

export function synchronizeBaseAppSessionTabs(onChange: (fromAnotherTab: boolean) => void) {
  const channel = openBroadcastChannel();
  let refreshing = false;

  function receive(message: unknown) {
    if (!refreshing && isSessionChange(message)) {
      refreshing = true;
      onChange(true);
    }
  }

  function receiveBroadcast(event: MessageEvent) {
    receive(event.data);
  }

  function receiveStorage(event: StorageEvent) {
    if (event.key !== SESSION_CHANGE_CHANNEL || !event.newValue) {
      return;
    }

    let message: unknown;
    try {
      message = JSON.parse(event.newValue);
    } catch {
      return;
    }
    receive(message);
  }

  channel?.addEventListener("message", receiveBroadcast);
  window.addEventListener("storage", receiveStorage);

  const marker = document.querySelector<HTMLMetaElement>(SESSION_CHANGE_META);
  const kind = marker?.content;
  marker?.remove();

  if (isSessionChangeKind(kind)) {
    publishSessionChange(channel, kind);
    onChange(false);
  }

  return () => {
    channel?.close();
    window.removeEventListener("storage", receiveStorage);
  };
}
