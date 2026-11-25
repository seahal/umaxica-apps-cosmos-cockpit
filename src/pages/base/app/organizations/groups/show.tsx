import Page, { type PageUpLink } from "@/components/ui/Page";

type Props = {
  title: string;
  members_label: string;
  empty_message: string;
  up_link: PageUpLink;
  avatars: { public_id: string; name: string }[];
};

export default function GroupShow({
  title,
  members_label: membersLabel,
  empty_message: emptyMessage,
  up_link: upLink,
  avatars,
}: Props) {
  return (
    <Page
      title={title}
      up={upLink}
      upVisit="inertia"
    >
      <section className="flex flex-col gap-2">
        <h2 className="text-xl font-semibold text-fg">{membersLabel}</h2>
        {avatars.length === 0 ? (
          <p className="text-fg-muted">{emptyMessage}</p>
        ) : (
          <ul className="list-disc space-y-2 ps-5">
            {avatars.map((avatar) => (
              <li key={avatar.public_id}>{avatar.name}</li>
            ))}
          </ul>
        )}
      </section>
    </Page>
  );
}
