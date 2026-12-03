// A vertical list of destinations, each one a full-width row inside one grouped panel.
//
// This is the shape most screens in the application actually are: pick a sign-in method, pick a
// verification factor, pick a settings screen, pick a preference. It was written out separately
// every time and had already drifted, so the same list of choices looked subtly different on each
// surface. `groupedListClass` is exported so read-only lists (such as linked providers) can share
// the exact same panel without re-stating it.
//
// A row whose `href` is null renders as text rather than a link. The dashboards use that for a
// ceremony the visitor cannot start from here, and the alternative — omitting it — would hide from
// the visitor that the ceremony exists at all.
import { Link } from "@inertiajs/react";

/** Whether following a row is a client-side visit or a document load. See `Page`'s `upVisit`. */
export type NavListVisit = "document" | "inertia";

export type NavListItem = {
  label: string;
  href: string | null;
  /** A second line under the label, when the label alone does not say where the row goes. */
  description?: string;
};

export const groupedListClass =
  "divide-y divide-line overflow-hidden rounded-2xl border border-line bg-surface shadow-card";

export const groupedRowClass =
  "flex min-h-13 items-center justify-between gap-4 px-4 py-3 text-base text-fg sm:px-5";

function Chevron() {
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.75"
      strokeLinecap="round"
      strokeLinejoin="round"
      className="size-4 shrink-0 text-fg-muted"
    >
      <path d="m7.5 4.5 5.5 5.5-5.5 5.5" />
    </svg>
  );
}

export default function NavList({
  items,
  visit = "document",
  label,
}: {
  items: NavListItem[];
  visit?: NavListVisit;
  /** Names the list for assistive technology when no heading above it does. */
  label?: string;
}) {
  return (
    <ul
      {...(label === undefined ? {} : { "aria-label": label })}
      className={groupedListClass}
    >
      <NavRows
        items={items}
        visit={visit}
      />
    </ul>
  );
}

export function GroupedNavList({
  groups,
  visit = "document",
}: {
  groups: { label: string; items: NavListItem[] }[];
  visit?: NavListVisit;
}) {
  return (
    <div className={groupedListClass}>
      {groups.map(({ label, items }) => (
        <section key={label}>
          <h2 className="border-b border-line bg-surface-muted px-4 py-2 text-sm font-semibold text-fg-muted sm:px-5">
            {label}
          </h2>
          <ul
            aria-label={label}
            className="divide-y divide-line"
          >
            <NavRows
              items={items}
              visit={visit}
            />
          </ul>
        </section>
      ))}
    </div>
  );
}

function NavRows({ items, visit }: { items: NavListItem[]; visit: NavListVisit }) {
  const linkClass = `${groupedRowClass} no-underline transition-colors hover:bg-press`;

  return (
    <>
      {items.map((item) => {
        const body = (
          <>
            <span className="flex min-w-0 flex-col gap-0.5">
              <span className="font-medium">{item.label}</span>
              {item.description ? (
                <span className="text-sm text-fg-muted">{item.description}</span>
              ) : null}
            </span>
            <Chevron />
          </>
        );

        return (
          <li key={item.label}>
            {item.href === null ? (
              <span className={`${groupedRowClass} text-fg-muted`}>
                <span className="flex min-w-0 flex-col gap-0.5">
                  <span className="font-medium">{item.label}</span>
                  {item.description ? <span className="text-sm">{item.description}</span> : null}
                </span>
              </span>
            ) : visit === "inertia" ? (
              <Link
                href={item.href}
                className={linkClass}
              >
                {body}
              </Link>
            ) : (
              <a
                href={item.href}
                className={linkClass}
              >
                {body}
              </a>
            )}
          </li>
        );
      })}
    </>
  );
}
