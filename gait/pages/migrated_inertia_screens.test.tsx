import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
}));

const { default: CredentialNameEdit } = await import("@/features/identity/CredentialNameEdit");
const { default: EmailSubscriptionEdit } =
  await import("@/features/identity/EmailSubscriptionEdit");
const { default: SocialIdentitiesIndex } =
  await import("@/features/identity/SocialIdentitiesIndex");
const { default: SessionsIndex } = await import("@/pages/base/app/sessions/index");
const { default: TechAccessDenialShow } = await import("@/pages/tech/org/access_denials/show");
const { default: TechDashboardShow } = await import("@/pages/tech/org/dashboards/show");
const { default: TechRootIndex } = await import("@/pages/tech/org/roots/index");

describe("migrated Inertia screens", () => {
  it("renders the sessions hub with its inventory, standing and dashboard links", () => {
    const markup = renderToStaticMarkup(
      <SessionsIndex
        title="Sessions"
        up_link={{ label: "Up", href: "/dashboard?ri=jp" }}
        links={[
          { label: "Active sessions", href: "/identity/sessions?ri=jp" },
          { label: "Account standing", href: "/identity/standing?ri=jp" },
        ]}
      />,
    );

    expect(markup).toMatch(/<h1[^>]*>Sessions<\/h1>/u);
    expect(markup).toContain('href="/dashboard?ri=jp"');
    expect(markup).toContain('href="/identity/sessions?ri=jp"');
    expect(markup).toContain('href="/identity/standing?ri=jp"');
    expect(markup).not.toContain("<form");
  });

  it("renders SocialIdentitiesIndex with providers and up link", () => {
    const markup = renderToStaticMarkup(
      <SocialIdentitiesIndex
        title="Social identities"
        up_link={{ label: "Identity", href: "/identity?ri=jp" }}
        providers={[
          { name: "Google", status_label: "Linked" },
          { name: "Apple", status_label: "Not linked" },
        ]}
      />,
    );

    expect(markup).toContain("Social identities");
    expect(markup).toContain('href="/identity?ri=jp"');
    expect(markup).toContain("Google");
    expect(markup).toContain("Linked");
    expect(markup).toContain("Apple");
    expect(markup).toContain("Not linked");
  });

  it("renders CredentialNameEdit with PATCH form and errors", () => {
    const markup = renderToStaticMarkup(
      <CredentialNameEdit
        title="Passkeys"
        up_link={{ label: "Back", href: "/identity/passkeys/1" }}
        form={{
          action: "/identity/passkeys/1",
          label: "Description",
          name: "Work key",
          required: true,
          maxlength: 32,
          submit_label: "Save",
        }}
        error_messages={["Invalid request"]}
      />,
    );

    expect(markup).toContain('action="/identity/passkeys/1"');
    expect(markup).toContain('name="credential[name]"');
    expect(markup).toContain("Invalid request");
  });

  it("renders EmailSubscriptionEdit editable and locked states", () => {
    const editableMarkup = renderToStaticMarkup(
      <EmailSubscriptionEdit
        title="Email preferences"
        address="user@example.test"
        editable={true}
        locked_message="Locked"
        up_link={{ label: "Back", href: "/identity/emails" }}
        form={{
          action: "/identity/emails/1",
          notifiable: true,
          notifiable_label: "Notifications",
          promotional: false,
          promotional_label: "Promotions",
          submit_label: "Save",
        }}
        error_messages={[]}
      />,
    );

    expect(editableMarkup).toContain('action="/identity/emails/1"');
    expect(editableMarkup).toContain('name="email[notifiable]"');
    expect(editableMarkup).toContain('name="email[promotional]"');

    const lockedMarkup = renderToStaticMarkup(
      <EmailSubscriptionEdit
        title="Email preferences"
        address="user@example.test"
        editable={false}
        locked_message="Preferences are locked."
        up_link={{ label: "Back", href: "/identity/emails" }}
        form={{
          action: "/identity/emails/1",
          notifiable: true,
          notifiable_label: "Notifications",
          promotional: false,
          promotional_label: "Promotions",
          submit_label: "Save",
        }}
        error_messages={[]}
      />,
    );

    expect(lockedMarkup).toContain("Preferences are locked.");
    expect(lockedMarkup).not.toContain("<form");
  });

  it("renders Tech Org root, dashboard, and access denial pages", () => {
    const rootMarkup = renderToStaticMarkup(
      <TechRootIndex
        title="Tech"
        heading="Tech console"
        description="Operator entry."
      />,
    );
    expect(rootMarkup).toContain("Tech console");
    expect(rootMarkup).toContain("Operator entry.");

    const dashboardMarkup = renderToStaticMarkup(
      <TechDashboardShow
        title="Dashboard"
        heading="Tech dashboard"
        description="Operations."
        tools_heading="Tools"
        empty_state="No tools yet."
      />,
    );
    expect(dashboardMarkup).toContain("Tech dashboard");
    expect(dashboardMarkup).toContain("Tools");
    expect(dashboardMarkup).toContain("No tools yet.");

    const denialMarkup = renderToStaticMarkup(
      <TechAccessDenialShow
        title="Access denied"
        heading="Access denied"
        description="Missing tech.access capability."
      />,
    );
    expect(denialMarkup).toContain("Access denied");
    expect(denialMarkup).toContain("Missing tech.access capability.");
  });
});
