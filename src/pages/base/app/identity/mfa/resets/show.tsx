import Page, { type PageUpLink } from "@/components/ui/Page";

type Props = {
  title: string;
  description: string;
  up_link: PageUpLink;
};

export default function MfaResetShow({ title, description, up_link: upLink }: Props) {
  return (
    <Page
      title={title}
      description={description}
      up={upLink}
      upVisit="inertia"
    />
  );
}
