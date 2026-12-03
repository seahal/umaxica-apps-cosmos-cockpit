import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
}));

const { default: MfaChallengeShow } = await import("@/pages/base/app/identity/mfa/challenges/show");
const { default: MfaResetShow } = await import("@/pages/base/app/identity/mfa/resets/show");

const upLink = { label: "Back", href: "/identity?ri=jp" };
const verificationLink = {
  label: "Continue",
  href: "/verification?ri=jp&return_target=%2Fidentity%2Fmfa%2Fchallenge",
};
const passkeyLink = { label: "Passkeys", href: "/identity/passkeys?ri=jp" };

describe("Base App MFA pages", () => {
  it.each([
    { prerequisite: { message: "Two passkeys are required", link: passkeyLink }, visible: true },
    { prerequisite: null, visible: false },
  ])("shows the passkey guidance only when provided ($visible)", ({ prerequisite, visible }) => {
    const markup = renderToStaticMarkup(
      <MfaChallengeShow
        title="MFA challenge"
        mode_label="Normal"
        unavailable_message="Mode change unavailable"
        prerequisite={prerequisite}
        sign_out_message="You will be signed out"
        verification_link={verificationLink}
        up_link={upLink}
      />,
    );

    expect(markup).toContain("Mode change unavailable");
    expect(markup).toContain("You will be signed out");
    expect(markup).toContain(
      'href="/verification?ri=jp&amp;return_target=%2Fidentity%2Fmfa%2Fchallenge"',
    );
    expect(markup).toContain('href="/identity?ri=jp"');
    expect(markup.includes("Two passkeys are required")).toBe(visible);
    expect(markup.includes('href="/identity/passkeys?ri=jp"')).toBe(visible);
  });

  it("explains that reset is unavailable without offering a reset action", () => {
    const markup = renderToStaticMarkup(
      <MfaResetShow
        title="MFA reset"
        description="Reset is unavailable"
        up_link={upLink}
      />,
    );

    expect(markup).toContain("Reset is unavailable");
    expect(markup).toContain('href="/identity?ri=jp"');
    expect(markup).not.toContain("<form");
    expect(markup).not.toContain("<button");
  });
});
