import NavList, { type NavListItem } from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";

export type DashboardGroup = {
  heading: string;
  items: NavListItem[];
};

export type DashboardSection = {
  heading: string;
  items?: NavListItem[];
  groups?: DashboardGroup[];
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
