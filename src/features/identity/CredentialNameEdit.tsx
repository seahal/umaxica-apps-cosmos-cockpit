// Edit screen for a credential display name (passkey description or TOTP title).
import Button from "@/components/ui/Button";
import ErrorList from "@/components/ui/ErrorList";
import type { PageUpLink } from "@/components/ui/Page";
import TextField from "@/components/ui/TextField";
import CredentialFormLayout from "@/features/identity/CredentialFormLayout";
import { csrfToken } from "@/lib/csrf";

export type CredentialNameEditProps = {
  title: string;
  up_link: PageUpLink;
  form: {
    action: string;
    label: string;
    name: string | null;
    required: boolean;
    maxlength: number | null;
    submit_label: string;
  };
  error_messages: string[];
};

export default function CredentialNameEdit({
  title,
  up_link: upLink,
  form,
  error_messages: errorMessages,
}: CredentialNameEditProps) {
  return (
    <CredentialFormLayout
      title={title}
      up={upLink}
      upVisit="inertia"
    >
      <form
        action={form.action}
        method="post"
        data-turbo="false"
        className="flex flex-col items-start gap-4"
      >
        <input
          type="hidden"
          name="_method"
          value="patch"
        />
        <input
          type="hidden"
          name="authenticity_token"
          value={csrfToken()}
        />

        <ErrorList errors={errorMessages} />

        <TextField
          label={form.label}
          name="credential[name]"
          defaultValue={form.name ?? ""}
          isRequired={form.required}
          {...(form.maxlength !== null ? { maxLength: form.maxlength } : {})}
        />

        <Button type="submit">{form.submit_label}</Button>
      </form>
    </CredentialFormLayout>
  );
}
