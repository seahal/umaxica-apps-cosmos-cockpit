import { expect, it, vi } from "vitest";

it("clears Inertia history before reloading after another tab changes the session", async () => {
  const browser = window;
  const clearHistory = vi.fn();
  const reload = vi.fn();

  vi.stubGlobal("BroadcastChannel", undefined);
  vi.stubGlobal("window", {
    addEventListener: browser.addEventListener.bind(browser),
    location: { reload },
  });
  vi.doMock("@inertiajs/react", () => ({ router: { clearHistory } }));

  await import("@/entrypoints/base/session_tabs");

  expect(clearHistory).not.toHaveBeenCalled();
  expect(reload).not.toHaveBeenCalled();

  browser.dispatchEvent(
    new StorageEvent("storage", {
      key: "umaxica-base-app-session-change",
      newValue: JSON.stringify({ kind: "rotated", timestamp: 123 }),
    }),
  );

  await vi.waitFor(() => expect(reload).toHaveBeenCalledTimes(1));
  expect(clearHistory).toHaveBeenCalledExactlyOnceWith();
  expect(clearHistory).toHaveBeenCalledBefore(reload);
});

it("clears Inertia history without reloading when this tab changed the session", async () => {
  vi.resetModules();
  const clearHistory = vi.fn();
  const reload = vi.fn();
  const browser = window;

  vi.stubGlobal("BroadcastChannel", undefined);
  vi.stubGlobal("window", {
    addEventListener: browser.addEventListener.bind(browser),
    removeEventListener: browser.removeEventListener.bind(browser),
    location: { reload },
  });
  vi.doMock("@inertiajs/react", () => ({ router: { clearHistory } }));
  const marker = document.createElement("meta");
  marker.setAttribute("name", "base-app-session-change");
  marker.setAttribute("content", "signed_out");
  document.head.append(marker);

  await import("@/entrypoints/base/session_tabs");

  await vi.waitFor(() => expect(clearHistory).toHaveBeenCalledExactlyOnceWith());
  await Promise.resolve();
  expect(reload).not.toHaveBeenCalled();
  vi.unstubAllGlobals();
});
