import { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";

import ThemeControls from "@/components/chrome/ThemeControls";
import { readString } from "@/lib/payload";
import type { ChromeThemeControls } from "@/types/inertia";

import { jsonBody, jsonResponse, stubFetchAnswering, stubFetchByMethod } from "../../support/http";

const controls: ChromeThemeControls = {
  hidden: false,
  endpoint_url: "/api/v0/guest/experience/theme",
  current_theme: "system",
  title: "テーマ",
  description: "この端末の表示テーマを選びます。",
  options: { system: "システム", light: "ライト", dark: "ダーク" },
};

type MediaListener = () => void;

let container: HTMLDivElement | undefined;
let root: Root | undefined;
let mediaMatches: boolean;
let listeners: MediaListener[];
let removedListeners: MediaListener[];

const mount = async (overrides: Partial<ChromeThemeControls> = {}) => {
  container = document.createElement("div");
  document.body.append(container);
  const mounted = createRoot(container);
  root = mounted;
  await act(async () => {
    mounted.render(<ThemeControls controls={{ ...controls, ...overrides }} />);
  });
};

// React Aria's RadioGroup generates the shared `name` itself, so the radios are located by type
// and value rather than by a name this component no longer chooses.
const radio = (value: string) =>
  container?.querySelector<HTMLInputElement>(`input[type="radio"][value="${value}"]`);

const selectedTheme = () =>
  [...(container?.querySelectorAll<HTMLInputElement>('input[type="radio"]') ?? [])].find(
    (input) => input.checked,
  )?.value;

const choose = async (value: string) => {
  await act(async () => {
    radio(value)?.click();
  });
};

const stubFetch = (patch: { theme?: string } | Error) => {
  const fetchMock = vi.fn().mockImplementation((_url: string, init?: RequestInit) => {
    if (init?.method !== "PATCH") {
      return Promise.resolve({ ok: false, status: 404 });
    }
    return patch instanceof Error
      ? Promise.reject(patch)
      : Promise.resolve({ ok: true, json: () => Promise.resolve(patch) });
  });
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
};

function clearCookies() {
  for (const part of document.cookie.split(";")) {
    const [key] = part.trim().split("=");
    if (key) {
      document.cookie = `${key}=; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/`;
    }
  }
}

beforeEach(() => {
  mediaMatches = false;
  listeners = [];
  removedListeners = [];
  clearCookies();
  document.documentElement.className = "";
  delete document.documentElement.dataset["theme"];
  document.head.innerHTML = '<meta name="csrf-token" content="csrf-token">';
  window.history.replaceState({}, "", "/?ri=jp");

  vi.stubGlobal(
    "matchMedia",
    vi.fn((query: string) => ({
      media: query,
      get matches() {
        return mediaMatches;
      },
      addEventListener: (_event: string, listener: MediaListener) => listeners.push(listener),
      removeEventListener: (_event: string, listener: MediaListener) =>
        removedListeners.push(listener),
    })),
  );
  vi.stubGlobal("fetch", vi.fn().mockResolvedValue({ ok: false, status: 404 }));
});

afterEach(() => {
  vi.unstubAllGlobals();
  const mounted = root;
  if (mounted) {
    act(() => {
      mounted.unmount();
    });
  }
  container?.remove();
  root = undefined;
  container = undefined;
  document.head.innerHTML = "";
  clearCookies();
});

describe("ThemeControls rendering", () => {
  test("renders one option per theme with the labels the server resolved", async () => {
    await mount();

    expect(container?.textContent).toContain(controls.title);
    expect(container?.textContent).toContain(controls.description);
    expect(container?.textContent).toContain("システム");
    expect(container?.textContent).toContain("ライト");
    expect(container?.textContent).toContain("ダーク");
  });

  // The surface decides whether the control belongs on the page at all.
  test("renders nothing when the surface hides the control", async () => {
    await mount({ hidden: true });

    expect(container?.textContent).toBe("");
  });

  test("uses the effective theme supplied by the server", async () => {
    await mount({ current_theme: "dark" });

    expect(selectedTheme()).toBe("dark");
    expect(document.documentElement.dataset["theme"]).toBe("dark");
  });

  test("uses the effective theme on server-side rendering", () => {
    vi.stubGlobal("document", undefined);

    const html = renderToStaticMarkup(
      <ThemeControls controls={{ ...controls, current_theme: "light" }} />,
    );

    expect(html).toContain('checked="" value="light"');
  });
});

describe("ThemeControls navigation", () => {
  test("updates the document and radio selection when a new page supplies a different theme", async () => {
    await mount({ current_theme: "dark" });

    await act(async () => {
      root?.render(<ThemeControls controls={{ ...controls, current_theme: "light" }} />);
    });

    expect(selectedTheme()).toBe("light");
    expect(document.documentElement.dataset["theme"]).toBe("light");
  });

  test("stops following the system setting once unmounted", async () => {
    await mount();

    act(() => {
      root?.unmount();
    });

    expect(removedListeners).toEqual(listeners);
  });
});

describe("ThemeControls endpoint", () => {
  // The path comes from the server-declared prop, so a family with a different endpoint is
  // served without the component knowing which family it is on.
  test("writes to the endpoint the chrome declared", async () => {
    const fetchMock = stubFetch({ theme: "dr" });

    await mount({ endpoint_url: "/declared/theme" });
    await choose("dark");

    const urls = fetchMock.mock.calls.map(([url]) => String(url));
    expect(urls.length).toBeGreaterThan(0);
    for (const url of urls) {
      expect(new URL(url).pathname).toBe("/declared/theme");
    }
  });
});

describe("ThemeControls selection", () => {
  test("persists the choice and applies the theme the server stored", async () => {
    const fetchMock = stubFetch({ theme: "dr" });

    await mount();
    await choose("dark");

    expect(selectedTheme()).toBe("dark");
    expect(document.documentElement.classList.contains("dark")).toBe(true);
    expect(fetchMock).toHaveBeenLastCalledWith(
      "http://localhost:3000/api/v0/guest/experience/theme?ri=jp",
      {
        method: "PATCH",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "X-CSRF-Token": "csrf-token",
        },
        body: JSON.stringify({ theme: "dark" }),
      },
    );
  });

  // The stored preference is the authority, so the control follows the server rather than the
  // choice it optimistically applied.
  test("reconciles with the theme the server actually stored", async () => {
    stubFetch({ theme: "li" });

    await mount();
    await choose("dark");

    expect(selectedTheme()).toBe("light");
    expect(document.documentElement.dataset["theme"]).toBe("light");
  });

  test("leaves the rendered theme in place when the write fails", async () => {
    stubFetch(new Error("offline"));

    await mount({ current_theme: "dark" });
    await choose("light");

    expect(selectedTheme()).toBe("dark");
    expect(document.documentElement.dataset["theme"]).toBe("dark");
  });

  test("keeps the displayed theme when the old guest endpoint refuses a state change", async () => {
    const fetchMock = vi.fn().mockResolvedValue(new Response(null, { status: 403 }));
    vi.stubGlobal("fetch", fetchMock);

    await mount({ current_theme: "dark" });
    await choose("light");

    expect(new URL(String(fetchMock.mock.calls[0]?.[0])).pathname).toBe(
      "/api/v0/guest/experience/theme",
    );
    expect(selectedTheme()).toBe("dark");
    expect(document.documentElement.dataset["theme"]).toBe("dark");
  });

  test("does not apply a colour until the server accepts the write", async () => {
    const { settlePending } = stubFetchByMethod({});

    await mount({ current_theme: "light" });
    expect(selectedTheme()).toBe("light");

    act(() => {
      radio("dark")?.click();
    });

    expect(document.documentElement.dataset["theme"]).toBe("light");
    expect(selectedTheme()).toBe("light");

    await act(async () => {
      settlePending(jsonResponse({ theme: "dr" }));
    });

    expect(selectedTheme()).toBe("dark");
    expect(document.documentElement.dataset["theme"]).toBe("dark");
  });

  test("follows the system setting while system is the selected theme", async () => {
    const storedCode: Record<string, string> = { dark: "dr", system: "sy" };
    stubFetchAnswering({
      GET: () => jsonResponse({}, 404),
      PATCH: (init) =>
        jsonResponse({ theme: storedCode[String(readString(jsonBody(init), "theme"))] }),
    });

    await mount();
    await choose("dark");
    expect(selectedTheme()).toBe("dark");
    await choose("system");
    expect(selectedTheme()).toBe("system");
    expect(document.documentElement.classList.contains("dark")).toBe(false);

    mediaMatches = true;
    await act(async () => {
      for (const listener of listeners) {
        listener();
      }
    });

    expect(document.documentElement.classList.contains("dark")).toBe(true);
    expect(selectedTheme()).toBe("system");
  });

  test("stops following the system setting after an explicit choice", async () => {
    stubFetch({ theme: "li" });

    await mount();
    await choose("light");

    mediaMatches = true;
    await act(async () => {
      for (const listener of listeners) {
        listener();
      }
    });

    expect(document.documentElement.classList.contains("dark")).toBe(false);
  });
});
