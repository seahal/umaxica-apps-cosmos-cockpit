import type { ReactNode } from "react";

import Page, { type PageUpLink } from "@/components/ui/Page";

export default function CredentialFormLayout({
  title,
  description,
  up,
  upVisit,
  children,
}: {
  title: string;
  description?: string;
  up: PageUpLink;
  upVisit?: "document" | "inertia";
  children: ReactNode;
}) {
  return (
    <Page
      title={title}
      {...(description === undefined ? {} : { description })}
      {...(upVisit === undefined ? {} : { upVisit })}
      up={up}
      width="narrow"
    >
      {children}
    </Page>
  );
}
