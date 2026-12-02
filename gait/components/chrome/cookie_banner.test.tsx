import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, expect, test, vi } from "vitest";

import CookieBanner from "@/components/chrome/CookieBanner";
import type { ChromeCookieControls } from "@/types/inertia";

const controls: ChromeCookieControls = {
  hidden: false,
  scope: "app",
  show_banner: true,
  save_error: "Could not save your cookie settings.",
  endpoint_url: "/api/v0/browser/consent",
  settings_url: "/browser/consent/edit?ri=jp",
  title: "Cookie settings",
  description_html: "Choose which optional cookies to allow.",
  close_button: "Close",
  reject_all: "Reject all",
  open_settings: "Open settings",
  accept_all: "Accept all",
};

beforeEach(() => {
  document.head.innerHTML = '<meta name="csrf-token" content="csrf-token">';
  window.history.replaceState({}, "", "/?ri=us&lx=en&ct=dr&tz=asia%2Ftokyo");
});

afterEach(() => {
  cleanup();
  document.head.innerHTML = "";
  vi.unstubAllGlobals();
});

test("renders no prompt for a valid browser decision", () => {
  const request = vi.fn();
  vi.stubGlobal("fetch", request);

  render(<CookieBanner controls={{ ...controls, show_banner: false }} />);

  expect(screen.queryByRole("region")).toBeNull();
  expect(request).not.toHaveBeenCalled();
});

test("a subsequent page can show the banner after the server reports a reset", () => {
  const { rerender } = render(<CookieBanner controls={{ ...controls, show_banner: false }} />);
  expect(screen.queryByRole("region")).toBeNull();

  rerender(<CookieBanner controls={controls} />);

  expect(screen.getByRole("region", { name: controls.title })).toBeTruthy();
  expect(screen.getByRole("link", { name: controls.open_settings }).getAttribute("href")).toBe(
    controls.settings_url,
  );
});

test("renders no duplicate prompt while the cookie settings form is open", () => {
  render(<CookieBanner controls={{ ...controls, hidden: true }} />);

  expect(screen.queryByRole("region")).toBeNull();
});

test.each([
  { action: controls.accept_all, value: true },
  { action: controls.reject_all, value: false },
])("records $action and hides the prompt after an accepted response", async ({ action, value }) => {
  const request = vi.fn().mockResolvedValue(new Response(null, { status: 204 }));
  vi.stubGlobal("fetch", request);

  render(<CookieBanner controls={controls} />);
  fireEvent.click(screen.getByRole("button", { name: action }));

  expect(request).toHaveBeenCalledWith(
    "http://localhost:3000/api/v0/browser/consent?ri=us&lx=en&ct=dr&tz=asia%2Ftokyo",
    {
      method: "PATCH",
      headers: {
        Accept: "application/json",
        "Content-Type": "application/json",
        "X-CSRF-Token": "csrf-token",
      },
      body: JSON.stringify({
        cookie: { consented: value, functional: value, performant: value, targetable: value },
      }),
    },
  );
  await waitFor(() => expect(screen.queryByRole("region")).toBeNull());
});

test("keeps the prompt and announces a failed save", async () => {
  vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response(null, { status: 403 })));

  render(<CookieBanner controls={controls} />);
  fireEvent.click(screen.getByRole("button", { name: controls.reject_all }));

  expect((await screen.findByRole("alert")).textContent).toBe(controls.save_error);
  expect(screen.getByRole("region", { name: controls.title })).toBeTruthy();
});

test("closing the banner makes no consent decision", () => {
  const request = vi.fn();
  vi.stubGlobal("fetch", request);

  render(<CookieBanner controls={controls} />);
  fireEvent.click(screen.getByRole("button", { name: controls.close_button }));

  expect(screen.queryByRole("region")).toBeNull();
  expect(request).not.toHaveBeenCalled();
});

test("renders nothing on a page that hides the cookie controls", () => {
  render(<CookieBanner controls={{ ...controls, hidden: true }} />);

  expect(screen.queryByRole("region")).toBeNull();
});

test("keeps the prompt and announces a failure when the request cannot be sent", async () => {
  vi.stubGlobal("fetch", vi.fn().mockRejectedValue(new TypeError("network down")));

  render(<CookieBanner controls={controls} />);
  fireEvent.click(screen.getByRole("button", { name: "Reject all" }));

  await waitFor(() =>
    expect(screen.getByText("Could not save your cookie settings.")).toBeTruthy(),
  );
  expect(screen.getByRole("button", { name: "Reject all" })).toBeTruthy();
});

test("offers only the settings link when the page has no consent endpoint", () => {
  const request = vi.fn();
  vi.stubGlobal("fetch", request);

  render(<CookieBanner controls={{ ...controls, endpoint_url: null }} />);

  expect(screen.getByRole("region", { name: controls.title })).toBeTruthy();
  expect(screen.getByRole("link", { name: controls.open_settings }).getAttribute("href")).toBe(
    controls.settings_url,
  );
  expect(screen.queryByRole("button", { name: controls.reject_all })).toBeNull();
  expect(request).not.toHaveBeenCalled();
});
