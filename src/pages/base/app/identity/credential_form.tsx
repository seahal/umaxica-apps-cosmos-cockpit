import CredentialFormLayout from "@/features/identity/CredentialFormLayout";

export default function CredentialForm({
  title,
  back_link: backLink,
  unavailable_message: unavailableMessage,
}: {
  title: string;
  back_link: { label: string; href: string };
  unavailable_message: string;
}) {
  return (
    <CredentialFormLayout
      title={title}
      up={backLink}
    >
      <p className="text-fg-muted">{unavailableMessage}</p>
    </CredentialFormLayout>
  );
}
