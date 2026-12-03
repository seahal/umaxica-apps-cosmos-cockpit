import { act } from "react";
import { createRoot } from "react-dom/client";
import { describe, expect, it } from "vitest";

import StepUpAdmission from "@/features/base/StepUpAdmission";

describe("Base step-up admission", () => {
  it("posts the selected intent and current document CSRF token without replaying the protected operation", () => {
    const meta = document.createElement("meta");
    meta.name = "csrf-token";
    meta.content = "first-token";
    document.head.append(meta);
    const container = document.createElement("div");
    document.body.append(container);
    const root = createRoot(container);
    try {
      act(() => {
        root.render(
          <StepUpAdmission
            title="Verify identity"
            description="Confirm before continuing."
            form={{
              action: "/verification?ri=jp",
              scope: "settings_birthdate",
              pt: "signed-return-path",
              return_target: "/settings/birthdate",
              submit_label: "Continue",
            }}
            cancel={{ href: "/identity?ri=jp", label: "Cancel" }}
          />,
        );
      });
      const form = container.querySelector("form");
      expect(form?.getAttribute("method")).toBe("post");
      expect(form?.getAttribute("action")).toBe("/verification?ri=jp");
      expect(container.querySelector('a[href="/identity?ri=jp"]')?.textContent).toBe("Cancel");
      meta.content = "current-token";
      act(() => {
        form?.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
      });
      expect(form).not.toBeNull();
      expect(Object.fromEntries(new FormData(form!))).toEqual({
        authenticity_token: "current-token",
        scope: "settings_birthdate",
        pt: "signed-return-path",
        return_target: "/settings/birthdate",
      });
    } finally {
      act(() => root.unmount());
      container.remove();
      meta.remove();
    }
  });

  it("does not synthesize a CSRF value when the browser no longer has the hidden field", () => {
    const container = document.createElement("div");
    document.body.append(container);
    const root = createRoot(container);
    try {
      act(() => {
        root.render(
          <StepUpAdmission
            title="Verify identity"
            description="Confirm before continuing."
            form={{
              action: "/verification?ri=jp",
              scope: "settings_birthdate",
              pt: "signed-return-path",
              return_target: "/settings/birthdate",
              submit_label: "Continue",
            }}
            cancel={{ href: "/identity?ri=jp", label: "Cancel" }}
          />,
        );
      });
      const form = container.querySelector("form");
      expect(form).not.toBeNull();
      container.querySelector('input[name="authenticity_token"]')?.remove();

      expect(() => {
        act(() => {
          form?.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
        });
      }).not.toThrow();
      expect([...new FormData(form!)].map(([name]) => name)).not.toContain("authenticity_token");
    } finally {
      act(() => root.unmount());
      container.remove();
    }
  });

  it("states that no method is registered and offers each server-supplied registration link", () => {
    const container = document.createElement("div");
    document.body.append(container);
    const root = createRoot(container);
    try {
      act(() => {
        root.render(
          <StepUpAdmission
            title="Verify identity"
            description="Confirm before continuing."
            form={null}
            unavailable={{
              message: "No verification method is registered.",
              registrations: [
                {
                  href: "/identity/passkey/enrollment/new?ri=jp",
                  label: "Add a passkey",
                },
                { href: "/email", label: "Verify an email address" },
                { href: "/totp", label: "Set up an authenticator" },
              ],
            }}
            cancel={{ href: "/identity?ri=jp", label: "Cancel" }}
          />,
        );
      });
      expect(container.querySelector("form")).toBeNull();
      expect(container.querySelector("output")?.textContent).toBe(
        "No verification method is registered.",
      );
      expect(
        container.querySelector('a[href="/identity/passkey/enrollment/new?ri=jp"]')?.textContent,
      ).toBe("Add a passkey");
      expect(container.querySelector('a[href="/email"]')?.textContent).toBe(
        "Verify an email address",
      );
      expect(container.querySelector('a[href="/totp"]')?.textContent).toBe(
        "Set up an authenticator",
      );
      expect(container.querySelector('a[href="/identity?ri=jp"]')?.textContent).toBe("Cancel");
    } finally {
      act(() => root.unmount());
      container.remove();
    }
  });

  it("states that no method is registered without a registration link when none is offered", () => {
    const container = document.createElement("div");
    document.body.append(container);
    const root = createRoot(container);
    try {
      act(() => {
        root.render(
          <StepUpAdmission
            title="Verify identity"
            description="Confirm before continuing."
            form={null}
            unavailable={{ message: "No verification method is registered.", registrations: [] }}
            cancel={{ href: "/identity?ri=jp", label: "Cancel" }}
          />,
        );
      });
      expect(container.querySelector("form")).toBeNull();
      expect(container.querySelectorAll("a")).toHaveLength(1);
    } finally {
      act(() => root.unmount());
      container.remove();
    }
  });
});

describe("Base step-up admission without a method", () => {
  it("refuses to render a form-less page that does not say why no method is available", () => {
    const container = document.createElement("div");
    document.body.append(container);
    const root = createRoot(container);
    const errors: unknown[] = [];
    const onError = (event: ErrorEvent) => {
      errors.push(event.error);
      event.preventDefault();
    };
    window.addEventListener("error", onError);
    const consoleError = console.error;
    console.error = () => {};
    try {
      expect(() =>
        act(() => {
          root.render(
            <StepUpAdmission
              title="Verify identity"
              description="Confirm before continuing."
              form={null}
              cancel={{ href: "/identity?ri=jp", label: "Cancel" }}
            />,
          );
        }),
      ).toThrow("Step-up page without a form must state why no method is available");
    } finally {
      console.error = consoleError;
      window.removeEventListener("error", onError);
      act(() => root.unmount());
      container.remove();
    }
  });
});
