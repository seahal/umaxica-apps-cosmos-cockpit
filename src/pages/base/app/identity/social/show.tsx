import { useId } from "react";

import Button from "@/components/ui/Button";
import ButtonLink from "@/components/ui/ButtonLink";
import Page, { type PageUpLink } from "@/components/ui/Page";
import { csrfToken } from "@/lib/csrf";

type Props = {
  provider: { name: string; status_label: string };
  up_link: PageUpLink;
  link?: {
    action: string;
    provider: string;
    label: string;
    available: boolean;
    unavailable_reason: string | null;
  } | null;
  link_error?: string | null;
  unlink: (PageUpLink & { available: boolean; unavailable_reason: string | null }) | null;
};

export default function SocialIdentityShow({
  provider,
  up_link: upLink,
  unlink,
  link,
  link_error,
}: Props) {
  const reasonId = useId();

  return (
    <Page
      title={provider.name}
      description={provider.status_label}
      up={upLink}
      upVisit="inertia"
      width="narrow"
    >
      {link_error ? <output className="text-sm text-fg-muted">{link_error}</output> : null}
      {link?.available ? (
        <form
          action={link.action}
          method="post"
          data-turbo="false"
        >
          <input
            type="hidden"
            name="provider"
            value={link.provider}
          />
          <input
            type="hidden"
            name="authenticity_token"
            value={csrfToken()}
          />
          <Button type="submit">{link.label}</Button>
        </form>
      ) : link ? (
        <div className="flex flex-wrap items-center gap-3">
          <Button
            isDisabled
            aria-describedby={reasonId}
          >
            {link.label}
          </Button>
          <p
            id={reasonId}
            className="text-sm text-fg-muted"
          >
            {link.unavailable_reason}
          </p>
        </div>
      ) : null}
      {unlink?.available ? (
        <div>
          <ButtonLink
            href={unlink.href}
            variant="secondary"
            inertia
          >
            {unlink.label}
          </ButtonLink>
        </div>
      ) : unlink ? (
        <div className="flex flex-wrap items-center gap-3">
          <Button
            variant="secondary"
            isDisabled
            aria-describedby={reasonId}
          >
            {unlink.label}
          </Button>
          <p
            id={reasonId}
            className="text-sm text-fg-muted"
          >
            {unlink.unavailable_reason}
          </p>
        </div>
      ) : null}
    </Page>
  );
}
