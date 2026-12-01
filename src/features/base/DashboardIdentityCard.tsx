import Card from "@/components/ui/Card";

export type DashboardIdentity = {
  display_name: string;
  /** Server-derived, same-origin image of the selected Avatar; absent when none exists. */
  avatar_image?: { src: string } | null;
};

export default function DashboardIdentityCard({ identity }: { identity: DashboardIdentity }) {
  return (
    <Card>
      <div className="flex items-center gap-3">
        {identity.avatar_image ? (
          <img
            src={identity.avatar_image.src}
            alt=""
            width={40}
            height={40}
            className="size-10 shrink-0 rounded-full object-cover"
          />
        ) : null}
        <p className="min-w-0 wrap-anywhere text-base font-semibold text-fg">
          {identity.display_name}
        </p>
      </div>
    </Card>
  );
}
