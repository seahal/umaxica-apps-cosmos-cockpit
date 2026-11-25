// The one page shell.
//
// Before this component every page built its own: an outer `<section>` with a hand-picked
// `max-w-*`, its own padding, its own `<header>`, and an `<h1>` whose classes were copied from
// whichever page was open at the time. Five different content widths were in use for the same kind
// of screen, and the padding was applied twice — once by `SurfaceLayout`'s `<main>` and again by
// the page inside it.
//
// `docs/design.md` already states the hierarchy every page follows — Up, Title, Description, Body.
// This component is that hierarchy expressed once, so a page declares what it is rather than how
// wide it should be.
import { Link } from "@inertiajs/react";
import type { ReactNode } from "react";

/**
 * The content width scale. Three steps, chosen by what the page holds rather than by how much copy
 * it happens to have today:
 *
 * - `narrow` a single-purpose ceremony: one field, one button, one decision
 * - `default` the ordinary page — a form, a short list, a settings panel
 * - `wide`    tabular data and multi-column content that a narrower column would force to scroll
 */
export type PageWidth = "narrow" | "default" | "wide";

const WIDTHS: Record<PageWidth, string> = {
  narrow: "max-w-md",
  default: "max-w-2xl",
  wide: "max-w-4xl",
};

export type PageUpLink = {
  label: string;
  href: string;
};

/**
 * How following the up link navigates.
 *
 * `document` is the default because a ceremony's parent screen usually sits on another surface, and
 * an Inertia visit to another origin is an XHR that CORS rejects. `inertia` is for the parent that
 * genuinely lives on this surface, where a client-side visit keeps the chrome mounted.
 */
export type PageUpVisit = "document" | "inertia";

export type PageProps = {
  /** The page's `<h1>`. Omitted only by a page that renders its own heading, such as the landing. */
  title?: string;
  /** One or two lines saying what the page is for. */
  description?: string;
  /** The link to the parent screen, rendered above the title. */
  up?: PageUpLink | null;
  upVisit?: PageUpVisit;
  /** Controls that belong to the page as a whole, rendered opposite the title. */
  actions?: ReactNode;
  width?: PageWidth;
  /** Absent on a page whose whole content is its heading and description. */
  children?: ReactNode;
};

export default function Page({
  title,
  description,
  up = null,
  upVisit = "document",
  actions,
  width = "default",
  children,
}: PageProps) {
  // The back button: a 44px round icon control at the top-left of every page that has a parent.
  // Its accessible name is the parent's label; the arrow itself is decorative.
  const UP_CLASS =
    "inline-flex size-11 items-center justify-center rounded-full bg-fill text-fg no-underline " +
    "transition-colors hover:bg-fill-hover";

  const upBody = (
    <>
      <svg
        aria-hidden="true"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="2"
        strokeLinecap="round"
        strokeLinejoin="round"
        className="size-5"
      >
        <path d="M19 12H5" />
        <path d="m12 19-7-7 7-7" />
      </svg>
      <span className="sr-only">{up?.label}</span>
    </>
  );

  const upLink = up ? (
    upVisit === "inertia" ? (
      <Link
        href={up.href}
        title={up.label}
        className={UP_CLASS}
      >
        {upBody}
      </Link>
    ) : (
      <a
        href={up.href}
        title={up.label}
        className={UP_CLASS}
      >
        {upBody}
      </a>
    )
  ) : null;

  return (
    <div className={`mx-auto flex w-full flex-col gap-8 ${WIDTHS[width]}`}>
      {upLink || title || description || actions ? (
        <header className="flex flex-col items-start gap-4">
          {upLink}

          {title || actions ? (
            <div className="flex w-full flex-wrap items-start justify-between gap-x-4 gap-y-2">
              {title ? (
                <h1 className="min-w-0 wrap-anywhere text-2xl leading-tight font-bold text-balance text-fg sm:text-3xl">
                  {title}
                </h1>
              ) : null}

              {actions ? (
                <div className="flex min-w-0 flex-wrap items-center gap-2">{actions}</div>
              ) : null}
            </div>
          ) : null}

          {description ? (
            <p className="ui-prose -mt-2 text-base text-pretty text-fg-muted">{description}</p>
          ) : null}
        </header>
      ) : null}

      {children}
    </div>
  );
}
