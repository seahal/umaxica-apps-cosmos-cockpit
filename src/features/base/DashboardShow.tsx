import NavList, { type NavListItem } from "@/components/ui/NavList";
import Page from "@/components/ui/Page";
import DashboardIdentityCard, {
  type DashboardIdentity,
} from "@/features/base/DashboardIdentityCard";

type DashboardLinks = {
  heading: string;
  items: NavListItem[];
};

export type DashboardShowProps = {
  title: string;
  description?: string;
  menu: DashboardLinks & { current_identity: DashboardIdentity };
  sections: DashboardLinks[];
};

export default function DashboardShow({ title, description, menu, sections }: DashboardShowProps) {
  return (
    <Page
      title={title}
      {...(description ? { description } : {})}
    >
      <section className="flex flex-col gap-3">
        <h2 className="text-base font-semibold text-fg">{menu.heading}</h2>
        <DashboardIdentityCard identity={menu.current_identity} />
        <NavList
          items={menu.items}
          visit="document"
        />
      </section>
      {sections.map(({ heading, items }) => (
        <section
          key={heading}
          className="flex flex-col gap-3"
        >
          <h2 className="text-base font-semibold text-fg">{heading}</h2>
          <NavList
            items={items}
            visit="document"
          />
        </section>
      ))}
    </Page>
  );
}
