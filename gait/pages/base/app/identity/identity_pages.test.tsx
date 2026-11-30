import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

// The identity pages submit through `router` and render `Link`, neither of which exists outside a
// booted Inertia application. `Link` is stubbed to the anchor it renders so the static markup stays
// assertable.
vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
  router: { get: vi.fn(), post: vi.fn(), patch: vi.fn(), delete: vi.fn() },
  usePage: () => ({ props: { errors: {} } }),
}));

const { default: ActivitiesIndex } = await import("@/pages/base/app/identity/activities/index");
const { default: BirthdateShow } = await import("@/pages/base/app/identity/birthdates/show");
const { default: PrivacyErasureNew } =
  await import("@/pages/base/app/identity/privacy/erasures/new");
const { default: PrivacyErasureStatusShow } =
  await import("@/pages/base/app/identity/privacy/erasure/statuses/show");

const backLink = { label: "Back", href: "/identity" };

describe("identity activities index", () => {
  const headings = {
    occurred_at: "Occurred at",
    activity: "Activity",
    device: "Device",
    source: "Source",
    risk: "Risk",
  };

  it("renders one row per activity", () => {
    const html = renderToStaticMarkup(
      <ActivitiesIndex
        title="Activity"
        description="Recent activity."
        empty_message="No activity."
        back_link={backLink}
        columns={headings}
        activities={[
          {
            occurred_at: "1 January 2026",
            activity: "Email updated",
            device: "Firefox / Linux",
            source: "Location unavailable",
            risk: "Low",
            risk_rank: 1,
          },
        ]}
      />,
    );

    expect(html).toContain("Email updated");
    expect(html).toContain("Firefox / Linux");
    expect(html).not.toContain("203.0.113.4");
    expect(html).not.toContain("{}");
    expect(html).not.toContain("No activity.");
  });

  it("renders the empty message with no activity", () => {
    const html = renderToStaticMarkup(
      <ActivitiesIndex
        title="Activity"
        description="Recent activity."
        empty_message="No activity."
        back_link={backLink}
        columns={headings}
        activities={[]}
      />,
    );

    expect(html).toContain("No activity.");
    expect(html).not.toContain("<table>");
  });
});

describe("identity birthdate show", () => {
  const base = {
    title: "Birthdate",
    description: "Your birthdate.",
    change_unavailable: "It cannot be changed.",
    birthdate_label: "Birthdate",
    not_set_label: "Not set",
    back_link: backLink,
  };

  it("renders the stored birthdate", () => {
    const html = renderToStaticMarkup(
      <BirthdateShow
        {...base}
        birthdate="2000-01-01"
      />,
    );

    expect(html).toContain("2000-01-01");
    expect(html).not.toContain("Not set");
  });

  it("renders the placeholder when no birthdate is stored", () => {
    const html = renderToStaticMarkup(
      <BirthdateShow
        {...base}
        birthdate={null}
      />,
    );

    expect(html).toContain("Not set");
  });
});

describe("identity privacy erasure screens", () => {
  it("shows that the request is unavailable", () => {
    const html = renderToStaticMarkup(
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

    expect(html).toContain("Requests cannot be submitted here at this time.");
    expect(html).toContain("Unavailable");
    expect(html).toContain("disabled");
  });

  it("renders an active request", () => {
    const html = renderToStaticMarkup(
      <PrivacyErasureStatusShow
        title="Privacy erasure status"
        empty_message="No privacy erasure request is active."
        privacy_request={{
          status_label: "Status: received",
          received_label: "Received: 2026-01-01",
          response_due_label: "Response due: 2026-02-01",
        }}
      />,
    );

    expect(html).toContain("Status: received");
    expect(html).not.toContain("No privacy erasure request is active.");
  });

  it("renders the empty status", () => {
    const html = renderToStaticMarkup(
      <PrivacyErasureStatusShow
        title="Privacy erasure status"
        empty_message="No privacy erasure request is active."
        privacy_request={null}
      />,
    );

    expect(html).toContain("No privacy erasure request is active.");
  });
});
