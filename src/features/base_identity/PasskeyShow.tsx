import { router } from "@inertiajs/react";

import Page from "@/components/ui/Page";

export type PasskeyShowProps = {
  title: string;
  description: string;
  back_link: { label: string; href: string };
  edit_link?: { label: string; href: string };
  removal?: { action: string; label: string; confirmation: string } | { blocked_reason: string };
  passkey: {
    description: string;
    description_label: string;
    created_at: string | null;
    last_used_at: string | null;
  };
};

export default function PasskeyShow({
  title,
  description,
  back_link: backLink,
  edit_link: editLink,
  removal,
  passkey,
}: PasskeyShowProps) {
  return (
    <Page
      title={title}
      description={description}
      up={backLink}
      width="narrow"
    >
      <dl className="flex flex-col gap-2 text-base">
        <div className="flex flex-wrap gap-2">
          <dt className="font-medium">{passkey.description_label}</dt>
          <dd>{passkey.description}</dd>
        </div>
        <div className="flex flex-wrap gap-2">
          <dt className="font-medium">Created</dt>
          <dd>{passkey.created_at ?? "-"}</dd>
        </div>
        <div className="flex flex-wrap gap-2">
          <dt className="font-medium">Last used</dt>
          <dd>{passkey.last_used_at ?? "-"}</dd>
        </div>
      </dl>
      {editLink ? <a href={editLink.href}>{editLink.label}</a> : null}
      <PasskeyRemoval removal={removal} />
    </Page>
  );
}

export function PasskeyRemoval({ removal }: { removal: PasskeyShowProps["removal"] }) {
  return removal && "action" in removal ? (
    <button
      type="button"
      onClick={() => {
        if (window.confirm(removal.confirmation)) {
          router.delete(removal.action);
        }
      }}
    >
      {removal.label}
    </button>
  ) : removal ? (
    <p>{removal.blocked_reason}</p>
  ) : null;
}
