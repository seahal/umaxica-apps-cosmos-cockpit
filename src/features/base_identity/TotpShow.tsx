import CredentialDetail from "@/features/base_identity/CredentialDetail";
import { PasskeyRemoval, type PasskeyShowProps } from "@/features/base_identity/PasskeyShow";

type Props = {
  title: string;
  description: string;
  back_link: { label: string; href: string };
  edit_link?: { label: string; href: string };
  removal?: PasskeyShowProps["removal"];
  totp: { public_id: string; title: string | null; last_otp_at: string; status: string };
};

export default function TotpShow({
  title,
  description,
  back_link: backLink,
  edit_link: editLink,
  removal,
  totp,
}: Props) {
  return (
    <CredentialDetail
      title={title}
      description={description}
      back_link={backLink}
      {...(editLink === undefined ? {} : { edit_link: editLink })}
      fields={[
        { term: "Reference", description: totp.public_id },
        { term: "Name", description: totp.title ?? "-" },
        { term: "Status", description: totp.status },
        { term: "Last used", description: totp.last_otp_at },
      ]}
    >
      <PasskeyRemoval removal={removal} />
    </CredentialDetail>
  );
}
