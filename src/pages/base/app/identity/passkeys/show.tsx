import CredentialDetail from "@/features/base_identity/CredentialDetail";
import { PasskeyRemoval, type PasskeyShowProps } from "@/features/base_identity/PasskeyShow";

export default function PasskeyShow(props: PasskeyShowProps) {
  const { title, description, back_link: backLink, edit_link: editLink, passkey, removal } = props;
  return (
    <CredentialDetail
      title={title}
      description={description}
      back_link={backLink}
      {...(editLink === undefined ? {} : { edit_link: editLink })}
      fields={[
        { term: passkey.description_label, description: passkey.description },
        { term: "Created", description: passkey.created_at ?? "-" },
        { term: "Last used", description: passkey.last_used_at ?? "-" },
      ]}
    >
      <PasskeyRemoval removal={removal} />
    </CredentialDetail>
  );
}
