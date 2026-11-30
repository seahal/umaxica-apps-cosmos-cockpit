import NavList, { type NavListItem } from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";

type Props = {
  title: string;
  links: NavListItem[];
  up_link: PageUpLink;
};

export default function SessionsIndex({ title, links, up_link: upLink }: Props) {
  return (
    <Page
      title={title}
      up={upLink}
      upVisit="inertia"
    >
      <NavList
        items={links}
        visit="inertia"
      />
    </Page>
  );
}
