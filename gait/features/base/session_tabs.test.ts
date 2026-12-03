import { expect, it, vi } from "vitest";

import { synchronizeBaseAppSessionTabs } from "@/features/base/session_tabs";

it.each(["rotated", "signed_out"])(
  "clears the initiating tab and relays a %s event to another tab",
  async (kind) => {
    const initiatingTab = vi.fn();
    const otherTab = vi.fn();
    const stopOtherTab = synchronizeBaseAppSessionTabs(otherTab);

    const marker = document.createElement("meta");
    marker.name = "base-app-session-change";
    marker.content = kind;
    document.head.append(marker);

    const stopInitiatingTab = synchronizeBaseAppSessionTabs(initiatingTab);
    try {
      expect(initiatingTab).toHaveBeenCalledExactlyOnceWith(false);
      expect(marker.isConnected).toBe(false);
      await vi.waitFor(() => expect(otherTab).toHaveBeenCalledExactlyOnceWith(true));
    } finally {
      stopInitiatingTab();
      stopOtherTab();
    }
  },
);

it("uses a storage event with only kind and timestamp when BroadcastChannel is unavailable", () => {
  vi.stubGlobal("BroadcastChannel", undefined);
  const storageWrite = vi.spyOn(Storage.prototype, "setItem");
  vi.spyOn(Date, "now").mockReturnValue(123);
  const initiatingTab = vi.fn();
  const otherTab = vi.fn();
  const stopOtherTab = synchronizeBaseAppSessionTabs(otherTab);

  const marker = document.createElement("meta");
  marker.name = "base-app-session-change";
  marker.content = "signed_out";
  document.head.append(marker);

  const stopInitiatingTab = synchronizeBaseAppSessionTabs(initiatingTab);
  try {
    expect(initiatingTab).toHaveBeenCalledExactlyOnceWith(false);
    expect(otherTab).not.toHaveBeenCalled();
    const key = "umaxica-base-app-session-change";
    const newValue = JSON.stringify({ kind: "signed_out", timestamp: 123 });
    expect(storageWrite).toHaveBeenCalledExactlyOnceWith(key, newValue);
    expect(window.localStorage.getItem(key)).toBeNull();

    window.dispatchEvent(new StorageEvent("storage", { key, newValue }));
    window.dispatchEvent(new StorageEvent("storage", { key, newValue: null }));

    expect(otherTab).toHaveBeenCalledExactlyOnceWith(true);
  } finally {
    stopInitiatingTab();
    stopOtherTab();
  }
});

it.each([
  { key: "another-surface", newValue: '{"kind":"rotated","timestamp":123}' },
  { key: "umaxica-base-app-session-change", newValue: null },
  { key: "umaxica-base-app-session-change", newValue: "" },
  { key: "umaxica-base-app-session-change", newValue: "invalid json" },
  { key: "umaxica-base-app-session-change", newValue: "null" },
  { key: "umaxica-base-app-session-change", newValue: '{"kind":"unknown","timestamp":123}' },
  { key: "umaxica-base-app-session-change", newValue: '{"kind":"rotated"}' },
  { key: "umaxica-base-app-session-change", newValue: '{"kind":"rotated","timestamp":0}' },
])("ignores invalid storage notifications (%j)", ({ key, newValue }) => {
  vi.stubGlobal("BroadcastChannel", undefined);
  const onChange = vi.fn();
  const stop = synchronizeBaseAppSessionTabs(onChange);
  try {
    window.dispatchEvent(new StorageEvent("storage", { key, newValue }));

    expect(onChange).not.toHaveBeenCalled();
  } finally {
    stop();
  }
});
