import type { router as inertiaRouter } from "@inertiajs/react";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import PasskeyShow, { PasskeyRemoval } from "@/features/base_identity/PasskeyShow";
import OrgPasskeysIndex from "@/pages/base/org/identity/passkeys/index";

const { destroy } = vi.hoisted(() => ({ destroy: vi.fn<typeof inertiaRouter.delete>() }));

vi.mock("@inertiajs/react", () => ({
  Link: "a",
  router: { delete: destroy },
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
  vi.restoreAllMocks();
});

const backLink = { label: "Identity", href: "/identity?ri=jp" };
const removal = {
  action: "/identity/passkeys/pk_1?ri=jp",
  label: "Remove passkey",
  confirmation: "Remove this passkey?",
};

describe("passkey removal", () => {
  it("deletes the passkey only after the visitor confirms", () => {
    vi.spyOn(window, "confirm").mockReturnValue(true);
    render(<PasskeyRemoval removal={removal} />);

    fireEvent.click(screen.getByRole("button", { name: "Remove passkey" }));

    expect(window.confirm).toHaveBeenCalledWith("Remove this passkey?");
    expect(destroy).toHaveBeenCalledExactlyOnceWith("/identity/passkeys/pk_1?ri=jp");
  });

  it("does nothing when the visitor declines the confirmation", () => {
    vi.spyOn(window, "confirm").mockReturnValue(false);
    render(<PasskeyRemoval removal={removal} />);

    fireEvent.click(screen.getByRole("button", { name: "Remove passkey" }));

    expect(destroy).not.toHaveBeenCalled();
  });

  it("states why removal is blocked instead of offering a button", () => {
    render(<PasskeyRemoval removal={{ blocked_reason: "This is your last sign-in method." }} />);

    expect(screen.getByText("This is your last sign-in method.")).toBeTruthy();
    expect(screen.queryByRole("button")).toBeNull();
  });

  it("renders nothing when the server offers no removal", () => {
    const { container } = render(<PasskeyRemoval removal={undefined} />);

    expect(container.textContent).toBe("");
  });
});

describe("passkey detail", () => {
  it("links to the edit screen when the server provides one", () => {
    render(
      <PasskeyShow
        title="Passkey"
        description="A passkey on this account."
        back_link={backLink}
        edit_link={{ label: "Rename", href: "/identity/passkeys/pk_1/edit?ri=jp" }}
        passkey={{
          description: "Laptop",
          description_label: "Name",
          created_at: "2026-11-01",
          last_used_at: null,
        }}
      />,
    );

    expect(screen.getByRole("link", { name: "Rename" }).getAttribute("href")).toBe(
      "/identity/passkeys/pk_1/edit?ri=jp",
    );
  });
});

describe("Base Org passkey list", () => {
  const copy = {
    title: "Passkeys",
    description: "Passkeys on this account.",
    back_link: backLink,
    empty_message: "No passkeys yet.",
  };

  it("lists each passkey as a link to its detail and offers the add action", () => {
    render(
      <OrgPasskeysIndex
        {...copy}
        add_link={{ label: "Add a passkey", href: "/identity/passkeys/new?ri=jp" }}
        passkeys={[
          {
            public_id: "pk_1",
            description: "Laptop",
            created_at: "2026-11-01",
            last_used_at: null,
            show_href: "/identity/passkeys/pk_1?ri=jp",
          },
        ]}
      />,
    );

    expect(screen.getByRole("link", { name: "Add a passkey" }).getAttribute("href")).toBe(
      "/identity/passkeys/new?ri=jp",
    );
    expect(screen.getByRole("link", { name: "Laptop" }).getAttribute("href")).toBe(
      "/identity/passkeys/pk_1?ri=jp",
    );
    expect(screen.queryByText("No passkeys yet.")).toBeNull();
  });

  it("shows the empty message and no add action when the server offers none", () => {
    render(
      <OrgPasskeysIndex
        {...copy}
        passkeys={[]}
      />,
    );

    expect(screen.getByText("No passkeys yet.")).toBeTruthy();
    expect(screen.queryByRole("link", { name: "Add a passkey" })).toBeNull();
  });
});
