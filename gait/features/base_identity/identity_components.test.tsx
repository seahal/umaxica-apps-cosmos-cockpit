import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
}));

const { default: PasskeyShow } = await import("@/features/base_identity/PasskeyShow");
const { default: CredentialListPage } = await import("@/features/base_identity/CredentialListPage");
const { default: TotpShow } = await import("@/features/base_identity/TotpShow");

const backLink = { label: "Back", href: "/identity" };

describe("Base passkey identity screens", () => {
  it("shows recorded credential details and an explicit placeholder for missing dates", () => {
    const markup = renderToStaticMarkup(
      <PasskeyShow
        title="Passkey"
        description="Credential details"
        back_link={backLink}
        passkey={{
          description: "Laptop",
          description_label: "Name",
          created_at: "2026-11-01",
          last_used_at: null,
        }}
      />,
    );

    expect(markup).toContain("Laptop");
    expect(markup).toContain("2026-11-01");
    expect(markup).toContain("Last used");
    expect(markup).toContain(">-</dd>");
  });

  it("shows a placeholder when the passkey has no creation timestamp", () => {
    const markup = renderToStaticMarkup(
      <PasskeyShow
        title="Passkey"
        description="Credential details"
        back_link={backLink}
        passkey={{
          description: "Security key",
          description_label: "Name",
          created_at: null,
          last_used_at: "2026-11-10",
        }}
      />,
    );

    expect(markup).toContain("Security key");
    expect(markup).toContain("2026-11-10");
    expect(markup).toContain("Created</dt><dd>-</dd>");
  });
});

describe("Base TOTP identity screens", () => {
  it("shows a named credential and uses a placeholder when it has no title", () => {
    const markup = renderToStaticMarkup(
      <TotpShow
        title="Authenticator"
        description="Authenticator details"
        back_link={backLink}
        totp={{ public_id: "tot_one", title: null, last_otp_at: "2026-11-11", status: "Active" }}
      />,
    );

    expect(markup).toContain("tot_one");
    expect(markup).toContain("Status");
    expect(markup).toContain("Active");
    expect(markup).toContain(">-</dd>");
  });
});

describe("Base credential list", () => {
  const common = {
    title: "Credentials",
    description: "Registered credentials",
    back_link: backLink,
    columns: ["Name", "Status"],
    empty_message: "No credentials.",
  };

  it("puts the back link and add action before the linked records table", () => {
    const markup = renderToStaticMarkup(
      <CredentialListPage
        {...common}
        add_link={{ label: "Add a passkey", href: "/identity/passkey/enrollment/new" }}
        rows={[
          { key: "first", href: "/identity/passkeys/first", cells: ["Laptop", "Active"] },
          { key: "second", href: null, cells: ["Phone", "Active"] },
        ]}
      />,
    );

    const back = markup.indexOf('href="/identity"');
    const add = markup.indexOf('href="/identity/passkey/enrollment/new"');
    const table = markup.indexOf("<table");

    expect(back).toBeGreaterThanOrEqual(0);
    expect(add).toBeGreaterThan(back);
    expect(table).toBeGreaterThan(add);
    expect(markup).toContain('<th scope="col">Name</th>');
    expect(markup).toContain('href="/identity/passkeys/first"');
    expect(markup).toContain("<td>Phone</td>");
    expect(markup).not.toContain(common.empty_message);
  });

  it("places the unavailable notice before a full-width empty row", () => {
    const markup = renderToStaticMarkup(
      <CredentialListPage
        {...common}
        add_unavailable_message="Adding a credential is unavailable."
        rows={[]}
      />,
    );

    const notice = markup.indexOf("Adding a credential is unavailable.");
    expect(notice).toBeGreaterThanOrEqual(0);
    expect(markup.indexOf("<table")).toBeGreaterThan(notice);
    expect(markup).toContain('<td colSpan="2">No credentials.</td>');
  });
});
