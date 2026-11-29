import type { ReactNode } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

import { SocialIdentityProviders } from "@/features/identity/SocialIdentitiesIndex";

// Marks Inertia links so the test can tell a client-side visit from a document load.
vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: ReactNode }) => (
    <a
      href={href}
      data-inertia-link="true"
    >
      {children}
    </a>
  ),
}));

describe("Social identity provider links", () => {
  it("open provider pages as document loads so Step-Up and enrollment redirects leave the Inertia app", () => {
    const markup = renderToStaticMarkup(
      <SocialIdentityProviders
        providers={[
          { name: "Google", status_label: "Not linked", href: "/identity/social/google?ri=jp" },
          { name: "Apple", status_label: "Linked", href: "/identity/social/apple?ri=jp" },
        ]}
      />,
    );

    expect(markup).toContain('href="/identity/social/google?ri=jp"');
    expect(markup).toContain('href="/identity/social/apple?ri=jp"');
    expect(markup).not.toContain("data-inertia-link");
  });
});
