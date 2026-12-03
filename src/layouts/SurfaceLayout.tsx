// The persistent layout every Inertia page of every surface renders inside.
//
// It replaces the header and footer that the surface ERB layouts used to build, and it is
// persistent in the Inertia sense: a visit swaps the page below it without remounting the chrome,
// so the cookie banner keeps its dismissed state and the theme control keeps its selection across
// navigation. It renders nothing it decides for itself — `chrome` is a shared prop assembled by
// SurfaceChrome on the server.
//
// The document structure here is plain semantic HTML on purpose. Landmarks, headings and lists are
// what assistive technology navigates by, and React Aria has nothing to add to them: it is an
// interaction layer, and there is no interaction in a header.
//
// Horizontal measure is owned here and nowhere else. The header, the main column and the footer all
// take `SHELL`, so the brand, the page title and the footer links sit on one vertical line at every
// width. A page picks how narrow it wants to be inside that column through `Page`'s `width`; it
// never restates the gutter.
import { router, usePage } from "@inertiajs/react";
import { useEffect, type ReactNode } from "react";

import CookieBanner from "@/components/chrome/CookieBanner";
import ThemeControls from "@/components/chrome/ThemeControls";
import DocumentLocale from "@/components/ui/DocumentLocale";
import { csrfToken } from "@/lib/csrf";
import type { SharedProps } from "@/types/inertia";

const SHELL = "mx-auto w-full max-w-4xl px-4 sm:px-6";

const NAV_LINK =
  "inline-flex min-h-10 items-center rounded-full bg-[var(--ui-fill)] px-4 py-1.5 text-sm font-medium text-fg " +
  "no-underline transition-colors hover:bg-[var(--ui-fill-hover)]";

export default function SurfaceLayout({ children }: { children: ReactNode }) {
  const { chrome, clear_history: clearHistory } = usePage<SharedProps>().props;

  useEffect(() => {
    if (chrome.locale === undefined && chrome.surface !== "com") {
      return;
    }

    if (chrome.locale !== "ja" && chrome.locale !== "en") {
      throw new Error("page locale is missing or unsupported");
    }

    document.documentElement.lang = chrome.locale;
  }, [chrome.locale, chrome.surface]);

  useEffect(() => {
    if (clearHistory) {
      router.clearHistory();
    }
  }, [clearHistory]);

  const footerLabel =
    typeof document === "undefined"
      ? undefined
      : document.querySelector<HTMLMetaElement>('meta[name="ui-footer"]')?.content;
  const informationLabel =
    typeof document === "undefined"
      ? undefined
      : document.querySelector<HTMLMetaElement>('meta[name="ui-information"]')?.content;

  return (
    <DocumentLocale>
      <div className="flex min-h-screen flex-col">
        <header className="sticky top-0 z-20 border-b border-line bg-canvas/85 backdrop-blur-md">
          {chrome.banner ? (
            <section
              aria-label={chrome.banner.title ?? informationLabel}
              className="border-b border-line bg-surface-muted"
            >
              <div className={`${SHELL} flex flex-col gap-0.5 py-2.5 text-sm text-fg`}>
                {chrome.banner.title ? (
                  <h2 className="font-semibold">{chrome.banner.title}</h2>
                ) : null}
                <p className="text-fg-muted">{chrome.banner.body}</p>
              </div>
            </section>
          ) : null}

          <div
            className={`${SHELL} flex flex-wrap items-center justify-between gap-x-6 gap-y-2 py-3.5`}
          >
            <p className="flex flex-wrap items-center gap-x-2 text-base font-bold tracking-tight text-fg">
              {chrome.brand.href ? (
                <a
                  href={chrome.brand.href}
                  className="no-underline hover:opacity-80"
                >
                  {chrome.brand.name}
                </a>
              ) : (
                <span>{chrome.brand.name}</span>
              )}
              {chrome.family_label ? (
                <span className="font-medium text-fg-muted">{chrome.family_label}</span>
              ) : null}
              <span className="rounded-full bg-[var(--ui-fill)] px-2.5 py-0.5 text-sm font-medium text-fg-muted">
                ({chrome.surface})
              </span>
            </p>

            {chrome.account_navigation ? (
              <nav aria-label={chrome.account_navigation.label}>
                <ul className="flex flex-wrap items-baseline gap-x-5 gap-y-2">
                  {chrome.account_navigation.links.map((link) => (
                    <li key={link.href}>
                      {chrome.account_navigation?.signed_in ? (
                        <form
                          action={link.href}
                          method="post"
                          data-turbo="false"
                        >
                          <input
                            type="hidden"
                            name="authenticity_token"
                            value={csrfToken()}
                          />
                          <button
                            type="submit"
                            className={NAV_LINK}
                          >
                            {link.label}
                          </button>
                        </form>
                      ) : (
                        <a
                          href={link.href}
                          className={NAV_LINK}
                        >
                          {link.label}
                        </a>
                      )}
                    </li>
                  ))}
                </ul>
              </nav>
            ) : null}
          </div>
        </header>

        <main
          id="main"
          tabIndex={-1}
          className="grow py-8 sm:py-12"
        >
          <div className={SHELL}>{children}</div>
        </main>

        {/*
        The footer is the page's floor, so it takes the canvas rather than the surface colour: the
        content above it sits on cards, and repeating the card colour down here made the page look
        like it ended twice.
      */}
        <footer className="mt-8 border-t border-line bg-canvas">
          <div className={`${SHELL} flex flex-col gap-6 py-8`}>
            {chrome.footer_navigation ? (
              <nav aria-label={footerLabel}>
                <ul className="flex flex-wrap gap-x-5 gap-y-2">
                  {chrome.footer_navigation.map((link) => (
                    <li key={link.href}>
                      <a
                        href={link.href}
                        className={NAV_LINK}
                      >
                        {link.label}
                      </a>
                    </li>
                  ))}
                </ul>
              </nav>
            ) : null}

            {chrome.theme_controls ? (
              <aside aria-label={chrome.theme_controls.title}>
                <ThemeControls controls={chrome.theme_controls} />
              </aside>
            ) : null}

            <p className="text-sm text-fg-muted">{chrome.copyright}</p>
          </div>
        </footer>

        {/* Consent remains a named region in document flow, so it cannot cover keyboard focus. */}
        {chrome.cookie_controls ? <CookieBanner controls={chrome.cookie_controls} /> : null}
      </div>
    </DocumentLocale>
  );
}
