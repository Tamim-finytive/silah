DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'FamilyRelationship') THEN
    CREATE TYPE "FamilyRelationship" AS ENUM (
      'SPOUSE',
      'SON',
      'DAUGHTER',
      'FATHER',
      'MOTHER',
      'BROTHER',
      'SISTER',
      'GRANDFATHER',
      'GRANDMOTHER',
      'OTHER'
    );
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS "family_members" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "family_head_id" UUID NOT NULL,
  "member_user_id" UUID,
  "name" VARCHAR(100) NOT NULL,
  "phone" VARCHAR(20),
  "relationship" "FamilyRelationship" NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "family_members_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "family_members_family_head_id_fkey"
    FOREIGN KEY ("family_head_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "family_members_member_user_id_fkey"
    FOREIGN KEY ("member_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS "idx_family_members_head"
  ON "family_members"("family_head_id");
CREATE INDEX IF NOT EXISTS "idx_family_members_user"
  ON "family_members"("member_user_id");
CREATE INDEX IF NOT EXISTS "idx_family_members_phone"
  ON "family_members"("phone");

ALTER TABLE "family_members" ENABLE ROW LEVEL SECURITY;
