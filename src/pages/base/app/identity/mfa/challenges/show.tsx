import ButtonLink from "@/components/ui/ButtonLink";
import Page, { type PageUpLink } from "@/components/ui/Page";
import TextLink from "@/components/ui/TextLink";

type Props = {
  title: string;
  mode_label: string;
  unavailable_message: string;
  prerequisite: { message: string; link: PageUpLink } | null;
  sign_out_message: string;
  verification_link: PageUpLink;
  up_link: PageUpLink;
};

export default function MfaChallengeShow({
  title,
  mode_label: modeLabel,
  unavailable_message: unavailableMessage,
  prerequisite,
  sign_out_message: signOutMessage,
  verification_link: verificationLink,
  up_link: upLink,
}: Props) {
  return (
    <Page
      title={title}
      up={upLink}
      upVisit="inertia"
    >
      <div className="flex flex-col items-start gap-4">
        <p>{modeLabel}</p>
        <p>{unavailableMessage}</p>
        {prerequisite && (
          <>
            <p>{prerequisite.message}</p>
            <TextLink href={prerequisite.link.href}>{prerequisite.link.label}</TextLink>
          </>
        )}
        <p>{signOutMessage}</p>
        <ButtonLink href={verificationLink.href}>{verificationLink.label}</ButtonLink>
      </div>
    </Page>
  );
}
