import { useId } from "react";

import Button from "@/components/ui/Button";
import ErrorList from "@/components/ui/ErrorList";
import Page, { type PageUpLink } from "@/components/ui/Page";
import type { TurnstileProps } from "@/features/identity/types";
import TurnstileWidget from "@/features/turnstile/TurnstileWidget";
import { csrfToken } from "@/lib/csrf";

type Props = {
  title: string;
  description: string;
  up_link: PageUpLink;
  form: {
    action: string;
    submit_label: string;
    turnstile: TurnstileProps;
    available: boolean;
    unavailable_reason: string | null;
  };
  error: string | null;
};

export default function SocialIdentityEdit({
  title,
  description,
  up_link: upLink,
  form,
  error,
}: Props) {
  const reasonId = useId();

  return (
    <Page
      title={title}
      description={description}
      up={upLink}
      upVisit="inertia"
      width="narrow"
    >
      {form.available ? (
        <form
          action={form.action}
          method="post"
          data-turbo="false"
          className="flex flex-col items-start gap-4"
        >
          <input
            type="hidden"
            name="_method"
            value="delete"
          />
          <input
            type="hidden"
            name="authenticity_token"
            value={csrfToken()}
          />
          <ErrorList errors={error ? [error] : []} />
          <TurnstileWidget
            site_key={form.turnstile.site_key}
            mode={form.turnstile.mode}
            action={form.turnstile.action}
            cdata={form.turnstile.cdata}
          />
          <Button
            variant="danger"
            type="submit"
          >
            {form.submit_label}
          </Button>
        </form>
      ) : (
        <div className="flex flex-wrap items-center gap-3">
          <Button
            variant="danger"
            isDisabled
            aria-describedby={reasonId}
          >
            {form.submit_label}
          </Button>
          <p
            id={reasonId}
            className="text-sm text-fg-muted"
          >
            {form.unavailable_reason}
          </p>
        </div>
      )}
    </Page>
  );
}
