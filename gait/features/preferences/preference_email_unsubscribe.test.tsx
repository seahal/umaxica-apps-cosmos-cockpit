import type { router as inertiaRouter } from "@inertiajs/react";
import { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { afterEach, describe, expect, it, vi } from "vitest";

const deleteRequest = vi.fn<typeof inertiaRouter.delete>();

vi.mock("@/features/turnstile/TurnstileWidget", () => ({
  default: ({ onToken }: { onToken?: (token: string) => void }) => (
    <button
      type="button"
      onClick={() => onToken?.("turnstile-token")}
    >
      challenge
    </button>
  ),
}));

vi.mock("@inertiajs/react", () => ({
  router: { delete: deleteRequest },
}));

const { default: PreferenceEmailUnsubscribe } =
  await import("@/features/preferences/PreferenceEmailUnsubscribe");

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

afterEach(() => {
  act(() => {
    root.unmount();
  });
  container.remove();
  deleteRequest.mockClear();
});

describe("PreferenceEmailUnsubscribe interaction", () => {
  const form = {
    action: "/preference/emails?token=abc",
    token: "signed-token",
    submit_label: "配信停止",
    turnstile_site_key: "site-key",
  };

  it("deletes with the signed token and the challenge response", () => {
    mount(
      <PreferenceEmailUnsubscribe
        title="配信停止"
        heading="配信を停止します"
        promotional
        description="確認してください"
        form={form}
      />,
    );

    const [challenge] = container.querySelectorAll("button");
    act(() => {
      challenge?.dispatchEvent(new MouseEvent("click", { bubbles: true }));
    });

    const formElement = container.querySelector<HTMLFormElement>("form")!;
    act(() => {
      formElement.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
    });

    expect(deleteRequest).toHaveBeenCalledWith("/preference/emails?token=abc", {
      data: { token: "signed-token", "cf-turnstile-response": "turnstile-token" },
    });
  });

  it("omits the form when promotional mail is already off", () => {
    mount(
      <PreferenceEmailUnsubscribe
        title="配信停止"
        heading="配信を停止します"
        promotional={false}
        description="確認してください"
        form={form}
      />,
    );

    expect(container.querySelector("form")).toBeNull();
  });

  it("omits the form when the server sent no token", () => {
    mount(
      <PreferenceEmailUnsubscribe
        title="配信停止"
        heading="配信を停止します"
        promotional
        description="確認してください"
        form={null}
      />,
    );

    expect(container.querySelector("form")).toBeNull();
  });
});
