import { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { afterEach, describe, expect, it, vi } from "vitest";

import { present } from "../../../../support/present";

// Mount the page to check that an unavailable erasure action cannot submit.
const post = vi.fn();

vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
  router: { post },
  usePage: () => ({ props: { errors: {} } }),
}));

// The challenge answers immediately so the submitted payload carries the issued token.
vi.mock("@/lib/turnstile", () => ({
  waitForTurnstileApi: () =>
    Promise.resolve({
      render: (_element: HTMLElement, options: { callback: (token: string) => void }) => {
        options.callback("tok_turnstile");
        return "widget";
      },
      execute: () => {},
      remove: () => {},
    }),
}));

const { default: PrivacyErasureNew } =
  await import("@/pages/base/app/identity/privacy/erasures/new");

let container: HTMLDivElement;
let root: Root;

const mount = (element: React.ReactElement) => {
  container = document.createElement("div");
  document.body.append(container);
  root = createRoot(container);
  act(() => {
    root.render(element);
  });
};

const clickButton = (label: string) => {
  const button = [...container.querySelectorAll("button")].find(
    (candidate) => candidate.textContent === label,
  );
  act(() => {
    button?.dispatchEvent(new MouseEvent("click", { bubbles: true }));
  });
};

afterEach(() => {
  act(() => {
    root.unmount();
  });
  container.remove();
  post.mockClear();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

describe("privacy erasure interaction", () => {
  it("does not submit an unavailable erasure request", () => {
    mount(
      <PrivacyErasureNew
        title="Early personal data erasure"
        notices={["Requests cannot be submitted here at this time."]}
        form={{
          action: "/identity/privacy/erasure",
          jurisdiction: "unknown",
          submit_label: "Unavailable",
        }}
      />,
    );
    expect(present(container.querySelector("button"), "unavailable button").disabled).toBe(true);
    expect(container.querySelector("form")).toBeNull();
    clickButton("Unavailable");
    expect(post).not.toHaveBeenCalled();
  });
});
