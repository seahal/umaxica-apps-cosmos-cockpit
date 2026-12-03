import Page, { type PageUpLink } from "@/components/ui/Page";

type AvatarShowProps = {
  title: string;
  handle: string | null;
  up_link: PageUpLink;
};

export default function AvatarShow({ title, handle, up_link: upLink }: AvatarShowProps) {
  return (
    <Page
      title={title}
      up={upLink}
      upVisit="inertia"
      {...(handle ? { description: handle } : {})}
    />
  );
}
