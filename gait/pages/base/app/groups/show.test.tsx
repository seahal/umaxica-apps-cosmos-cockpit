import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import GroupShow from "@/pages/base/app/organizations/groups/show";

describe("base app organization group detail", () => {
  const props = {
    title: "My group",
    members_label: "Avatars",
    empty_message: "No avatars in this group",
    up_link: { label: "Up", href: "/organizations/org-1/groups?ri=jp" },
  };

  it("renders the group name, member names, and a link back to the organization group list", () => {
    const html = renderToStaticMarkup(
      <GroupShow
        {...props}
        avatars={[{ public_id: "avatar-1", name: "Example Avatar" }]}
      />,
    );

    expect(html).toContain("My group");
    expect(html).toContain("<li>Example Avatar</li>");
    expect(html).toContain('href="/organizations/org-1/groups?ri=jp"');
    expect(html).not.toContain(props.empty_message);
  });

  it("renders the empty state when there are no visible members", () => {
    const html = renderToStaticMarkup(
      <GroupShow
        {...props}
        avatars={[]}
      />,
    );

    expect(html).toContain(props.empty_message);
  });
});
