import NavList, { type NavListItem } from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";

type IdentitySection = {
  heading: string;
  lists: { heading?: string; items: NavListItem[] }[];
};

type IdentityShowProps = {
  title: string;
  description: string;
  up_link: PageUpLink;
  sections: IdentitySection[];
};

const headingClass = "text-base font-semibold text-fg";

export default function IdentityShow({
  title,
  description,
  up_link: upLink,
  sections,
}: IdentityShowProps) {
  return (
    <Page
      title={title}
      description={description}
      up={upLink}
      upVisit="inertia"
    >
      {sections.map(({ heading, lists }) => (
        <section
          key={heading}
          className="flex flex-col gap-3"
        >
          <h2 className={headingClass}>{heading}</h2>
          {lists.map(({ heading: listHeading, items }) =>
            listHeading ? (
              <div
                key={listHeading}
                className="flex flex-col gap-2"
              >
                <h3 className={headingClass}>{listHeading}</h3>
                <NavList
                  items={items}
                  visit="document"
                />
              </div>
            ) : (
              <NavList
                key="primary"
                items={items}
                visit="document"
              />
            ),
          )}
        </section>
      ))}
    </Page>
  );
}
