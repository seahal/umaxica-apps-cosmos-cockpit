import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";

import IdentitySessionsIndex from "@/pages/base/app/identity/sessions/index";

const props = {
  title: "Sessions",
  description: "Active sessions",
  inventory_url: "/identity/sessions?ri=jp",
  loading_message: "Loading sessions",
  unavailable_message: "Could not load sessions",
  empty_message: "No active sessions",
  current_label: "Current session",
  created_label: "Created",
  expires_label: "Expires",
  sign_out_label: "Sign out this session",
  sign_out_all_label: "Sign out other sessions",
  sign_out_confirmation: "Revoke this session?",
  sign_out_all_confirmation: "Sign out of all other Base App sessions?",
  cancel_label: "Cancel",
  up_link: { label: "Up", href: "/sessions?ri=jp" },
};

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  document.querySelector('meta[name="csrf-token"]')?.remove();
});

describe("Base App session inventory", () => {
  it("fetches action references outside Inertia and renders native CSRF-protected forms", async () => {
    const user = userEvent.setup();
    const submit = vi.spyOn(HTMLFormElement.prototype, "submit").mockImplementation(() => {});
    const token = document.createElement("meta");
    token.name = "csrf-token";
    token.content = "test-csrf-token";
    document.head.append(token);
    const individualAction = "/sessions/signed-test-reference/sign_out?ri=jp";
    const allAction = "/sessions/other?ri=jp";
    const fetchInventory = vi.fn().mockResolvedValue(
      Response.json({
        sessions: [
          { current: true, created: "Today", expires: "Tomorrow", sign_out_url: null },
          {
            current: false,
            created: "Yesterday",
            expires: "Today",
            sign_out_url: individualAction,
          },
        ],
        sign_out_all_url: allAction,
      }),
    );
    vi.stubGlobal("fetch", fetchInventory);

    render(<IdentitySessionsIndex {...props} />);

    expect(screen.getByRole("status").textContent).toBe("Loading sessions");
    const current = await screen.findByText("Current session");
    const item = current.closest("li");
    expect(item?.querySelector("form")).toBeNull();
    expect(fetchInventory).toHaveBeenCalledExactlyOnceWith(
      props.inventory_url,
      expect.objectContaining({
        headers: { Accept: "application/json" },
        cache: "no-store",
        mode: "same-origin",
        credentials: "same-origin",
        redirect: "error",
      }),
    );

    const list = screen.getByRole("list");
    const individual = within(list).getByRole("button", { name: props.sign_out_label });
    const all = screen.getByRole("button", { name: props.sign_out_all_label });

    for (const [button, action, message, label] of [
      [individual, individualAction, props.sign_out_confirmation, props.sign_out_label],
      [all, allAction, props.sign_out_all_confirmation, props.sign_out_all_label],
    ] as const) {
      const form = button.closest("form");
      expect(form).toBeInstanceOf(HTMLFormElement);
      expect(form?.getAttribute("action")).toBe(action);
      expect(form?.method).toBe("post");
      expect(form?.dataset["turbo"]).toBe("false");
      expect(form?.querySelector('input[name="_method"]')?.getAttribute("value")).toBe("delete");
      expect(form?.querySelector('input[name="authenticity_token"]')?.getAttribute("value")).toBe(
        "test-csrf-token",
      );

      submit.mockClear();
      await user.click(button);
      const dialog = await screen.findByRole("dialog", { name: message });
      expect(submit).not.toHaveBeenCalled();
      await user.click(within(dialog).getByRole("button", { name: props.cancel_label }));
      expect(screen.queryByRole("dialog", { name: message })).toBeNull();
      expect(submit).not.toHaveBeenCalled();

      await user.click(button);
      const confirmation = await screen.findByRole("dialog", { name: message });
      await user.click(within(confirmation).getByRole("button", { name: label }));
      expect(submit).toHaveBeenCalledTimes(1);
      expect(submit.mock.contexts[0]).toBe(form);
    }
  });

  it("shows an empty inventory without any revocation controls", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(Response.json({ sessions: [], sign_out_all_url: null })),
    );

    render(<IdentitySessionsIndex {...props} />);

    await screen.findByText(props.empty_message);
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("refuses an inventory containing a cross-origin form action", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue(
        Response.json({
          sessions: [
            {
              current: false,
              created: "Yesterday",
              expires: "Today",
              sign_out_url: "//other.example.test/sign_out",
            },
          ],
          sign_out_all_url: null,
        }),
      ),
    );

    render(<IdentitySessionsIndex {...props} />);

    await screen.findByText(props.unavailable_message);
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("does not show revocation controls when the inventory request is refused", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response(null, { status: 401 })));

    render(<IdentitySessionsIndex {...props} />);

    await screen.findByText(props.unavailable_message);
    expect(screen.queryByRole("button")).toBeNull();
  });
});
