import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it } from "vitest";

import SocialIdentityEdit from "@/pages/base/app/identity/social/edit";
import SocialIdentityShow from "@/pages/base/app/identity/social/show";

const turnstile = { site_key: "site", mode: "execute" as const, action: null, cdata: null };

it("shows the unavailable unlink reason as the disabled provider button's description", async () => {
  const user = userEvent.setup();
  const reason = "Unlinking is currently unavailable.";
  render(
    <SocialIdentityShow
      provider={{ name: "Google", status_label: "Linked" }}
      up_link={{ label: "Back", href: "/identity" }}
      unlink={{
        label: "Unlink",
        href: "/identity/social/google/edit",
        available: false,
        unavailable_reason: reason,
      }}
    />,
  );

  const button = screen.getByRole("button", { name: "Unlink", description: reason });
  expect(button.hasAttribute("disabled")).toBe(true);
  expect(screen.getByText(reason)).toBeTruthy();
  expect(screen.queryByRole("link", { name: "Unlink" })).toBeNull();
  await user.tab();
  expect(document.activeElement).toBe(screen.getByRole("link", { name: "Back" }));
  await user.tab();
  expect(document.activeElement).not.toBe(button);
});

it("offers no unlink control when the provider has no binding", () => {
  render(
    <SocialIdentityShow
      provider={{ name: "Apple", status_label: "Not linked" }}
      up_link={{ label: "Back", href: "/identity" }}
      unlink={null}
    />,
  );

  expect(screen.queryByRole("button", { name: "Unlink" })).toBeNull();
  expect(screen.queryByRole("link", { name: "Unlink" })).toBeNull();
});

it("offers the provider-specific link form when Governance enables it", () => {
  const { container } = render(
    <SocialIdentityShow
      provider={{ name: "Apple", status_label: "Not linked" }}
      up_link={{ label: "Back", href: "/identity" }}
      unlink={null}
      link={{
        provider: "apple",
        label: "Link account",
        action: "/identity/social/start",
        available: true,
        unavailable_reason: null,
      }}
    />,
  );

  expect(screen.getByRole("button", { name: "Link account" }).getAttribute("type")).toBe("submit");
  expect(container.querySelector("form")?.getAttribute("action")).toBe("/identity/social/start");
  expect(container.querySelector<HTMLInputElement>('input[name="provider"]')?.value).toBe("apple");
});

it("shows the unavailable link reason and no form when Governance disables linking", () => {
  const reason = "Linking is currently unavailable.";
  const { container } = render(
    <SocialIdentityShow
      provider={{ name: "Apple", status_label: "Not linked" }}
      up_link={{ label: "Back", href: "/identity" }}
      unlink={null}
      link={{
        provider: "apple",
        label: "Link account",
        action: "/identity/social/start",
        available: false,
        unavailable_reason: reason,
      }}
    />,
  );

  expect(
    screen
      .getByRole("button", { name: "Link account", description: reason })
      .hasAttribute("disabled"),
  ).toBe(true);
  expect(screen.getByText(reason)).toBeTruthy();
  expect(container.querySelector("form")).toBeNull();
});

it("shows a link failure inline on the provider page", () => {
  const reason = "Linking could not be completed.";
  render(
    <SocialIdentityShow
      provider={{ name: "Apple", status_label: "Not linked" }}
      up_link={{ label: "Back", href: "/identity" }}
      unlink={null}
      link_error={reason}
    />,
  );

  expect(screen.getByRole("status").textContent).toBe(reason);
});

it("shows a disabled confirmation and no submittable form when unlinking is unavailable", () => {
  const reason = "Unlinking is currently unavailable.";
  const { container } = render(
    <SocialIdentityEdit
      title="Unlink Apple"
      description="You can no longer use Apple to sign in after unlinking it."
      up_link={{ label: "Back", href: "/identity/social/apple" }}
      form={{
        action: "/identity/social/apple",
        submit_label: "Unlink",
        turnstile,
        available: false,
        unavailable_reason: reason,
      }}
      error={null}
    />,
  );

  expect(
    screen.getByRole("button", { name: "Unlink", description: reason }).hasAttribute("disabled"),
  ).toBe(true);
  expect(screen.getByText(reason)).toBeTruthy();
  expect(container.querySelector("form")).toBeNull();
});

it("supplies the confirmation form when Governance enables unlinking", () => {
  const { container } = render(
    <SocialIdentityEdit
      title="Unlink Apple"
      description="You can no longer use Apple to sign in after unlinking it."
      up_link={{ label: "Back", href: "/identity/social/apple" }}
      form={{
        action: "/identity/social/apple",
        submit_label: "Unlink",
        turnstile,
        available: true,
        unavailable_reason: null,
      }}
      error={null}
    />,
  );

  const button = screen.getByRole("button", { name: "Unlink" });
  expect(button.hasAttribute("disabled")).toBe(false);
  expect(button.getAttribute("type")).toBe("submit");
  expect(container.querySelector("form")?.getAttribute("action")).toBe("/identity/social/apple");
  // The stealth challenge's token travels with the unlink request (docs/security/turnstile.md).
  expect(container.querySelector('form input[name="cf-turnstile-response"]')).not.toBeNull();
});
