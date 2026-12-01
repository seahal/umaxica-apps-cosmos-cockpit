import Page, { type PageUpLink } from "@/components/ui/Page";

type Props = { title: string; body: string; up_link: PageUpLink };

export default function MembershipShow({ title, body, up_link: upLink }: Props) {
  return (
    <Page
      title={title}
      description={body}
      up={upLink}
      upVisit="inertia"
    />
  );
}
