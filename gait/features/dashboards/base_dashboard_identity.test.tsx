import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import type { DashboardShowProps } from "@/features/base/DashboardShow";
import SurfaceDashboard from "@/features/base/SurfaceDashboard";
import BaseAppDashboardsShow from "@/pages/base/app/dashboards/show";
import IdentityShow from "@/pages/base/app/identities/show";
import BaseOrgDashboardsShow from "@/pages/base/org/dashboards/show";

const props: DashboardShowProps = {
  title: "Dashboard",
  menu: {
    heading: "Menu links",
    current_identity: { display_name: "Selected Persona" },
    items: [
      { label: "Display preferences", href: "/identity/experience?ri=jp" },
      { label: "Switcher", href: "/identity/switcher?ri=jp" },
    ],
  },
  sections: [
    {
      heading: "Primary links",
      items: [
        { label: "Sessions", href: "/sessions?ri=jp" },
        { label: "Identity", href: "/identity?ri=jp" },
      ],
    },
    {
      heading: "Development links",
      items: [{ label: "Offline", href: "/offline?ri=jp" }],
    },
  ],
};

describe("Base Dashboard identity navigation", () => {
  it("renders the selected Persona before Display preferences and Switcher", () => {
    const markup = renderToStaticMarkup(<BaseAppDashboardsShow {...props} />);
    const identityIndex = markup.indexOf("Selected Persona");
    const preferenceIndex = markup.indexOf("Display preferences");
    const switcherIndex = markup.indexOf("Switcher");

    expect(identityIndex).toBeGreaterThanOrEqual(0);
    expect(identityIndex).toBeLessThan(preferenceIndex);
    expect(preferenceIndex).toBeLessThan(switcherIndex);
  });

  it("renders the server-supplied Avatar image before the Persona name", () => {
    const markup = renderToStaticMarkup(
      <BaseAppDashboardsShow
        {...props}
        menu={{
          ...props.menu,
          current_identity: {
            display_name: "Selected Persona",
            avatar_image: { src: "/dashboard/avatar_image?v=abc" },
          },
        }}
      />,
    );

    expect(markup).toContain('src="/dashboard/avatar_image?v=abc"');
    expect(markup.indexOf("<img")).toBeLessThan(markup.indexOf("Selected Persona"));
  });

  it("renders no image element when the identity has no Avatar image", () => {
    const markup = renderToStaticMarkup(<BaseAppDashboardsShow {...props} />);

    expect(markup).not.toContain("<img");
    expect(markup).toContain("Selected Persona");
  });

  it("renders an unlinked grouped item and omits empty items", () => {
    const markup = renderToStaticMarkup(
      <SurfaceDashboard
        title="Dashboard"
        sections={[
          {
            heading: "Available actions",
            groups: [
              {
                heading: "Unavailable",
                items: [{ label: "Passkey setup", href: null }],
              },
            ],
            items: [],
          },
          { heading: "No active identity" },
        ]}
      />,
    );

    expect(markup).toContain("Passkey setup");
    expect(markup).not.toContain("<img");
    expect(markup).not.toContain('href="null"');
  });

  it("renders the optional dashboard description", () => {
    const markup = renderToStaticMarkup(
      <SurfaceDashboard
        title="Dashboard"
        description="Current identity settings."
        sections={[]}
      />,
    );

    expect(markup).toContain("Current identity settings.");
  });

  it("renders email, telephone, Google and Apple in one contact methods section", () => {
    const markup = renderToStaticMarkup(
      <IdentityShow
        title="Identity"
        description="Signed in"
        up_link={{ href: "/dashboard?ri=jp", label: "Dashboard" }}
        sections={[
          {
            heading: "Profile",
            lists: [{ items: [{ label: "Birthdate", href: "/identity/birthdate" }] }],
          },
          {
            heading: "Contact methods",
            lists: [
              {
                items: [
                  { label: "Email", href: "/identity/emails" },
                  { label: "Telephone", href: "/identity/telephones" },
                ],
              },
              {
                heading: "ソーシャル連携",
                items: [
                  { label: "Google", description: "Connected", href: "/identity/social/google" },
                  { label: "Apple", description: "Not connected", href: "/identity/social/apple" },
                ],
              },
            ],
          },
        ]}
      />,
    );

    const sections = Array.from(
      markup.matchAll(/<section[^>]*>.*?<\/section>/gu),
      ([section]) => section,
    );
    const profile = sections.find((section) => section.includes(">Profile<"));
    const contactMethods = sections.find((section) => section.includes(">Contact methods<"));

    expect(profile?.match(/href="([^"]+)"/gu)).toEqual(['href="/identity/birthdate"']);
    expect(contactMethods?.match(/href="([^"]+)"/gu)).toEqual([
      'href="/identity/emails"',
      'href="/identity/telephones"',
      'href="/identity/social/google"',
      'href="/identity/social/apple"',
    ]);
    expect(contactMethods).toMatch(
      /href="\/identity\/telephones".*<h3[^>]*>ソーシャル連携<\/h3>.*href="\/identity\/social\/google"/u,
    );
    expect(contactMethods).toContain("Connected");
    expect(contactMethods).toContain("Not connected");
  });

  it("renders the Org description and ordered administration links without adding an Avatar", () => {
    const markup = renderToStaticMarkup(
      <BaseOrgDashboardsShow
        title="Dashboard"
        description="Operator dashboard"
        menu={{
          heading: "Menu links",
          current_identity: { display_name: "Selected Operator" },
          items: [{ label: "Switcher", href: "/switcher?ri=jp" }],
        }}
        sections={[
          { heading: "Primary links", items: [{ label: "Identity", href: "/identity?ri=jp" }] },
          { heading: "Administration", items: [{ label: "Support", href: "/support?ri=jp" }] },
        ]}
      />,
    );

    expect(markup).toContain("Operator dashboard");
    expect(markup).toContain("Selected Operator");
    expect(markup).not.toContain("<img");
    expect(Array.from(markup.matchAll(/href="([^"]+)"/gu), ([, href]) => href)).toEqual([
      "/switcher?ri=jp",
      "/identity?ri=jp",
      "/support?ri=jp",
    ]);
  });

  it("keeps App dashboard destinations in menu, primary and development order", () => {
    const markup = renderToStaticMarkup(<BaseAppDashboardsShow {...props} />);
    const sections = Array.from(markup.matchAll(/<section[^>]*>.*?<\/section>/gu), ([section]) =>
      Array.from(section.matchAll(/href="([^"]+)"/gu), ([, href]) => href),
    );

    expect(sections).toEqual([
      ["/identity/experience?ri=jp", "/identity/switcher?ri=jp"],
      ["/sessions?ri=jp", "/identity?ri=jp"],
      ["/offline?ri=jp"],
    ]);
  });
});
