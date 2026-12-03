import type { ReactNode } from "react";

import DescriptionList from "@/components/ui/DescriptionList";
import Page from "@/components/ui/Page";
import TextLink from "@/components/ui/TextLink";

type Link = { label: string; href: string };

export default function CredentialDetail({
  title,
  back_link: backLink,
  fields,
  description,
  notice,
  children,
  edit_link: editLink,
}: {
  title: string;
  back_link: Link;
  fields: { term: string; description: string }[];
  description?: string;
  notice?: string;
  children?: ReactNode;
  edit_link?: Link;
}) {
  return (
    <Page
      title={title}
      {...(description === undefined ? {} : { description })}
      up={backLink}
    >
      <DescriptionList items={fields} />
      {notice ? <p className="text-fg-muted">{notice}</p> : null}
      {editLink ? <TextLink href={editLink.href}>{editLink.label}</TextLink> : null}
      {children}
    </Page>
  );
}
