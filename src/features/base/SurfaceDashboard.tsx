import Card from "@/components/ui/Card";
import NavList from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";
import {
  SocialIdentityProviders,
  type SocialIdentityProvider,
} from "@/features/identity/SocialIdentitiesIndex";
// Base dashboard and identity hub sections are resolved by the owning controller.

export type DashboardItem = {
  label: string;
  href: string | null;
};

export type DashboardGroup = {
  heading: string;
  items: DashboardItem[];
};

export type DashboardSection = {
  heading: string;
  current_identity?: {
    display_name: string;
    /** Server-derived, same-origin image of the selected Avatar; absent when none exists. */
    avatar_image?: { src: string } | null;
  };
  items?: DashboardItem[];
  groups?: DashboardGroup[];
  providers?: SocialIdentityProvider[];
};

export type SurfaceDashboardProps = {
  title: string;
  description?: string;
  sections: DashboardSection[];
  /** Absent on the dashboard itself; identity and similar screens send the parent dashboard. */
  up_link?: PageUpLink | null;
};

// Destinations stay document visits: a hub links to screens that are not all Inertia pages
// (standalone ceremonies, ERB documents), and an Inertia visit to one of those would fail.
export default function SurfaceDashboard({
  title,
  description,
  sections,
  up_link: upLink = null,
}: SurfaceDashboardProps) {
  return (
    <Page
      title={title}
      {...(description ? { description } : {})}
      up={upLink}
      upVisit="inertia"
    >
      {sections.map((section) => (
        <section
          key={section.heading}
          className="flex flex-col gap-3"
        >
          <h2 className="text-base font-semibold text-fg">{section.heading}</h2>

          {section.current_identity ? (
            <Card>
              <div className="flex items-center gap-3">
                {section.current_identity.avatar_image ? (
                  <img
                    src={section.current_identity.avatar_image.src}
                    alt=""
                    width={40}
                    height={40}
                    className="size-10 shrink-0 rounded-full object-cover"
                  />
                ) : null}
                <p className="min-w-0 wrap-anywhere text-base font-semibold text-fg">
                  {section.current_identity.display_name}
                </p>
              </div>
            </Card>
          ) : null}

          {section.providers ? <SocialIdentityProviders providers={section.providers} /> : null}

          {section.groups?.map((group) => (
            <div
              key={group.heading}
              className="flex flex-col gap-2"
            >
              <h3 className="text-sm font-medium text-fg-muted">{group.heading}</h3>
              <NavList items={group.items} />
            </div>
          ))}

          {section.items && section.items.length > 0 ? <NavList items={section.items} /> : null}
        </section>
      ))}
    </Page>
  );
}
