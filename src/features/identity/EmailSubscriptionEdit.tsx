// Per-address email subscription preference edit screen.
import Button from "@/components/ui/Button";
import Checkbox from "@/components/ui/Checkbox";
import ErrorList from "@/components/ui/ErrorList";
import type { PageUpLink } from "@/components/ui/Page";
import { PasskeyRemoval, type PasskeyShowProps } from "@/features/base_identity/PasskeyShow";
import CredentialFormLayout from "@/features/identity/CredentialFormLayout";
import { csrfToken } from "@/lib/csrf";

export type EmailSubscriptionEditProps = {
  title: string;
  address: string;
  editable: boolean;
  locked_message: string;
  up_link: PageUpLink;
  form: {
    action: string;
    notifiable: boolean;
    notifiable_label: string;
    promotional: boolean;
    promotional_label: string;
    submit_label: string;
  };
  error_messages: string[];
  // Offered only on the App surface; the Org surface omits it.
  removal?: PasskeyShowProps["removal"];
};

export default function EmailSubscriptionEdit({
  title,
  address,
  editable,
  locked_message: lockedMessage,
  up_link: upLink,
  form,
  error_messages: errorMessages,
  removal,
}: EmailSubscriptionEditProps) {
  return (
    <CredentialFormLayout
      title={title}
      description={address}
      up={upLink}
      upVisit="inertia"
    >
      {editable ? (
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

          <div>
            <input
              type="hidden"
              name="email[notifiable]"
              value="0"
            />
            <Checkbox
              name="email[notifiable]"
              value="1"
              defaultSelected={form.notifiable}
            >
              {form.notifiable_label}
            </Checkbox>
          </div>

          <div>
            <input
              type="hidden"
              name="email[promotional]"
              value="0"
            />
            <Checkbox
              name="email[promotional]"
              value="1"
              defaultSelected={form.promotional}
            >
              {form.promotional_label}
            </Checkbox>
          </div>

          <Button type="submit">{form.submit_label}</Button>
        </form>
      ) : (
        <p className="text-base text-fg-muted">{lockedMessage}</p>
      )}
      <PasskeyRemoval removal={removal} />
    </CredentialFormLayout>
  );
}
