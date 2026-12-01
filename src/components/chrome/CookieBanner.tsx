import { useState } from "react";

import Button from "@/components/ui/Button";
import ButtonLink from "@/components/ui/ButtonLink";
import { csrfToken, preferenceQueryParameters, sameOriginEndpoint } from "@/lib/request";
import type { ChromeCookieControls } from "@/types/inertia";

function cookieEndpointUrl(endpointUrl: string): string {
  const endpoint = sameOriginEndpoint(endpointUrl);
  for (const [key, value] of preferenceQueryParameters()) {
    endpoint.searchParams.set(key, value);
  }
  return endpoint.toString();
}

export default function CookieBanner({ controls }: { controls: ChromeCookieControls }) {
  if (controls.hidden || !controls.show_banner) {
    return null;
  }

  if (controls.endpoint_url === null) {
    return (
      <section
        id="cookie-banner"
        aria-labelledby="cookie-title"
        className="border-t border-line bg-surface"
      >
        <div className="mx-auto flex max-w-4xl flex-wrap items-center gap-3 p-4">
          <h2
            id="cookie-title"
            className="text-sm font-semibold text-fg"
          >
            {controls.title}
          </h2>
          <ButtonLink
            variant="secondary"
            size="sm"
            href={controls.settings_url}
          >
            {controls.open_settings}
          </ButtonLink>
        </div>
      </section>
    );
  }

  return (
    <CookieBannerPrompt
      controls={controls}
      endpointUrl={controls.endpoint_url}
    />
  );
}

function CookieBannerPrompt({
  controls,
  endpointUrl,
}: {
  controls: ChromeCookieControls;
  endpointUrl: string;
}) {
  const [dismissed, setDismissed] = useState<ChromeCookieControls>();
  const [failed, setFailed] = useState<ChromeCookieControls>();
  const [submitting, setSubmitting] = useState(false);

  if (dismissed === controls) {
    return null;
  }

  const submitConsent = async (consented: boolean) => {
    setSubmitting(true);
    setFailed(undefined);

    try {
      const response = await fetch(cookieEndpointUrl(endpointUrl), {
        method: "PATCH",
        headers: {
          Accept: "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": csrfToken(),
        },
        body: JSON.stringify({
          cookie: {
            consented,
            functional: consented,
            performant: consented,
            targetable: consented,
          },
        }),
      });

      if (response.ok) {
        setDismissed(controls);
      } else {
        setFailed(controls);
      }
    } catch {
      setFailed(controls);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    // A landmark, not a dialog. It previously declared `role="dialog"` while providing none of
    // what that role promises — no `aria-modal`, no focus trap, no Escape, and nothing stopping
    // the page behind it being read. Announcing a dialog and then behaving like a banner is worse
    // than announcing nothing, because it tells assistive technology the rest of the page is
    // unavailable when it is not. A labelled `<section>` describes what this actually is: a
    // persistent region the actor can reach, ignore, or dismiss.
    <section
      id="cookie-banner"
      aria-labelledby="cookie-title"
      className="border-t border-line bg-surface"
    >
      <div className="relative mx-auto flex max-w-4xl flex-col gap-3 p-4">
        <Button
          variant="ghost"
          size="sm"
          onPress={() => setDismissed(controls)}
          aria-label={controls.close_button}
          className="absolute top-2 right-2 rounded-full p-2"
        >
          <svg
            xmlns="http://www.w3.org/2000/svg"
            className="size-4"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            aria-hidden="true"
          >
            <line
              x1="18"
              y1="6"
              x2="6"
              y2="18"
            />
            <line
              x1="6"
              y1="6"
              x2="18"
              y2="18"
            />
          </svg>
        </Button>

        <h2
          id="cookie-title"
          className="pr-8 text-sm font-semibold text-fg"
        >
          {controls.title}
        </h2>

        <p className="text-base text-fg-muted">{controls.description_html}</p>

        {failed === controls ? (
          <p
            role="alert"
            className="text-base text-error"
          >
            {controls.save_error}
          </p>
        ) : null}

        <div className="flex flex-wrap gap-2">
          <Button
            variant="secondary"
            size="sm"
            isDisabled={submitting}
            onPress={() => void submitConsent(false)}
          >
            {controls.reject_all}
          </Button>

          <ButtonLink
            variant="secondary"
            size="sm"
            href={controls.settings_url}
          >
            {controls.open_settings}
          </ButtonLink>

          <Button
            size="sm"
            isDisabled={submitting}
            onPress={() => void submitConsent(true)}
          >
            {controls.accept_all}
          </Button>
        </div>
      </div>
    </section>
  );
}
