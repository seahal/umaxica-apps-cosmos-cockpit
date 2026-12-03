import { renderToStaticMarkup } from "react-dom/server";
import { expect, it, vi } from "vitest";

vi.mock("@inertiajs/react", () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => (
    <a href={href}>{children}</a>
  ),
}));

const { default: MembershipIndex } =
  await import("@/pages/base/app/organizations/memberships/index");
const { default: MembershipShow } = await import("@/pages/base/app/organizations/memberships/show");

it("shows the organization and lets the reader open a unit membership and return to the list", () => {
  const listPath = "/organizations/example/memberships?ri=jp";
  const detailPath = "/organizations/example/memberships/1?ri=jp";
  const list = renderToStaticMarkup(
    <MembershipIndex
      title="Memberships"
      body="Example Studio"
      empty="No memberships"
      entries={[{ public_id: "1", label: "Design Unit", href: detailPath }]}
    />,
  );

  expect(list).toContain("Example Studio");
  expect(list).toContain("Design Unit");
  expect(list).toContain(`href="${detailPath}"`);

  const detail = renderToStaticMarkup(
    <MembershipShow
      title="Design Unit"
      body="Your membership in Example Studio."
      up_link={{ label: "Back to memberships", href: listPath }}
    />,
  );

  expect(detail).toContain("Design Unit");
  expect(detail).toContain("Your membership in Example Studio.");
  expect(detail).toContain(`href="${listPath}"`);
});
