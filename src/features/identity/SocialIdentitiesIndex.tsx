// Linked social identity providers for the signed-in actor.
import NavList, { groupedListClass, groupedRowClass } from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";

export type SocialIdentityProvider = {
  name: string;
  status_label: string;
  href?: string;
};

export type SocialIdentitiesIndexProps = {
  title: string;
  up_link: PageUpLink;
  providers: SocialIdentityProvider[];
};

export default function SocialIdentitiesIndex({
  title,
  up_link: upLink,
  providers,
}: SocialIdentitiesIndexProps) {
  return (
    <Page
      title={title}
      width="narrow"
      up={upLink}
      upVisit="inertia"
    >
      <SocialIdentityProviders providers={providers} />
    </Page>
  );
}

export function SocialIdentityProviders({ providers }: { providers: SocialIdentityProvider[] }) {
  if (providers.some((provider) => provider.href !== undefined)) {
    return (
      // Document visits: a provider page may answer with a Step-Up redirect or an ERB enrollment
      // ceremony, which an Inertia visit would render inside its error modal.
      <NavList
        visit="document"
        items={providers.map(({ name, status_label: statusLabel, href }) => ({
          label: name,
          description: statusLabel,
          href: href ?? null,
        }))}
      />
    );
  }

  return (
    <dl className={groupedListClass}>
      {providers.map((provider) => (
        <div
          key={provider.name}
          className={groupedRowClass}
        >
          <dt className="font-medium">{provider.name}</dt>
          <dd className="rounded-full bg-fill px-3 py-0.5 text-sm text-fg-muted">
            {provider.status_label}
          </dd>
        </div>
      ))}
    </dl>
  );
}
