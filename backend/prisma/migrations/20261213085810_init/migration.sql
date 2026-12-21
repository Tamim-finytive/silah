-- CreateEnum
CREATE TYPE "Language" AS ENUM ('en', 'ta');

-- CreateEnum
CREATE TYPE "MasjidApprovalStatus" AS ENUM ('PENDING', 'APPROVED', 'REJECTED');

-- CreateEnum
CREATE TYPE "SupportRequestStatus" AS ENUM ('OPEN', 'IN_PROGRESS', 'RESOLVED');

-- CreateEnum
CREATE TYPE "RoleType" AS ENUM ('SUPER_ADMIN', 'ADMIN', 'FINANCE', 'ANNOUNCEMENT');

-- CreateEnum
CREATE TYPE "ScheduleType" AS ENUM ('RAMZAN_TIMETABLE', 'TARAWEEH', 'TAHAJJUD', 'EID_UL_FITR', 'EID_UL_ADHA', 'JUMMAH_SPECIAL', 'MILAD', 'OTHER');

-- CreateEnum
CREATE TYPE "AnnouncementCategory" AS ENUM ('GENERAL', 'PRAYER_CHANGE', 'EVENT', 'EMERGENCY');

-- CreateEnum
CREATE TYPE "SandhaFrequency" AS ENUM ('MONTHLY', 'QUARTERLY', 'HALF_YEARLY', 'YEARLY');

-- CreateEnum
CREATE TYPE "PaymentStatus" AS ENUM ('PAID', 'PARTIAL', 'PENDING', 'REJECTED', 'WAIVED');

-- CreateEnum
CREATE TYPE "PaymentMethod" AS ENUM ('CASH', 'UPI', 'BANK_TRANSFER', 'OTHER');

-- CreateEnum
CREATE TYPE "Platform" AS ENUM ('ANDROID', 'IOS');

-- CreateTable
CREATE TABLE "users" (
    "id" UUID NOT NULL,
    "phone" VARCHAR(20) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "avatar_url" VARCHAR(500),
    "language" "Language" NOT NULL DEFAULT 'en',
    "is_super_admin" BOOLEAN NOT NULL DEFAULT false,
    "is_onboarded" BOOLEAN NOT NULL DEFAULT false,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "address" TEXT,

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "support_requests" (
    "id" UUID NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "phone" VARCHAR(20) NOT NULL,
    "subject" VARCHAR(160) NOT NULL,
    "message" TEXT NOT NULL,
    "status" "SupportRequestStatus" NOT NULL DEFAULT 'OPEN',
    "reviewed_by" UUID,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "support_requests_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "masjids" (
    "id" UUID NOT NULL,
    "name" VARCHAR(200) NOT NULL,
    "name_ta" VARCHAR(200),
    "address" TEXT NOT NULL,
    "latitude" DECIMAL(10,8),
    "longitude" DECIMAL(11,8),
    "city" VARCHAR(100) NOT NULL,
    "state" VARCHAR(100),
    "country" VARCHAR(100) NOT NULL DEFAULT 'India',
    "phone" VARCHAR(20),
    "photo_url" VARCHAR(500),
    "map_url" VARCHAR(500),
    "qr_token" VARCHAR(64) NOT NULL,
    "qr_token_expires_at" TIMESTAMPTZ(6),
    "approval_status" "MasjidApprovalStatus" NOT NULL DEFAULT 'PENDING',
    "rejection_reason" TEXT,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "masjids_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "roles" (
    "id" UUID NOT NULL,
    "name" "RoleType" NOT NULL,
    "description" TEXT,

    CONSTRAINT "roles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "masjid_admins" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "role_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "masjid_admins_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "memberships" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "is_primary" BOOLEAN NOT NULL DEFAULT false,
    "joined_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "memberships_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "prayer_times" (
    "id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "date" DATE NOT NULL,
    "fajr_adhan" VARCHAR(8),
    "fajr_jamaah" VARCHAR(8) NOT NULL,
    "sunrise" VARCHAR(8),
    "dhuhr_adhan" VARCHAR(8),
    "dhuhr_jamaah" VARCHAR(8) NOT NULL,
    "asr_adhan" VARCHAR(8),
    "asr_jamaah" VARCHAR(8) NOT NULL,
    "sunset" VARCHAR(8),
    "maghrib_adhan" VARCHAR(8),
    "maghrib_jamaah" VARCHAR(8) NOT NULL,
    "isha_adhan" VARCHAR(8),
    "isha_jamaah" VARCHAR(8) NOT NULL,
    "jummah_khutbah" VARCHAR(8),
    "jummah_jamaah" VARCHAR(8),
    "updated_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "prayer_times_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "prayer_schedule_periods" (
    "id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "start_date" DATE NOT NULL,
    "end_date" DATE,
    "sunrise" VARCHAR(8),
    "sunset" VARCHAR(8),
    "fajr_adhan" VARCHAR(8),
    "fajr_jamaah" VARCHAR(8) NOT NULL,
    "dhuhr_adhan" VARCHAR(8),
    "dhuhr_jamaah" VARCHAR(8) NOT NULL,
    "asr_adhan" VARCHAR(8),
    "asr_jamaah" VARCHAR(8) NOT NULL,
    "maghrib_adhan" VARCHAR(8),
    "maghrib_jamaah" VARCHAR(8) NOT NULL,
    "isha_adhan" VARCHAR(8),
    "isha_jamaah" VARCHAR(8) NOT NULL,
    "jummah_khutbah" VARCHAR(8),
    "jummah_jamaah" VARCHAR(8),
    "updated_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "prayer_schedule_periods_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ramadan_day_schedules" (
    "id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "date" DATE NOT NULL,
    "sehri_end" VARCHAR(8) NOT NULL,
    "iftar_time" VARCHAR(8) NOT NULL,
    "notes" TEXT,
    "created_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ramadan_day_schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "special_schedules" (
    "id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "type" "ScheduleType" NOT NULL,
    "title" VARCHAR(200) NOT NULL,
    "title_ta" VARCHAR(200),
    "start_date" DATE NOT NULL,
    "end_date" DATE,
    "start_time" VARCHAR(8) NOT NULL,
    "end_time" VARCHAR(8),
    "notes" TEXT,
    "notes_ta" TEXT,
    "created_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "special_schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "announcements" (
    "id" UUID NOT NULL,
    "masjid_id" UUID,
    "created_by" UUID NOT NULL,
    "category" "AnnouncementCategory" NOT NULL,
    "title" VARCHAR(300) NOT NULL,
    "title_ta" VARCHAR(300),
    "body" TEXT NOT NULL,
    "body_ta" TEXT,
    "image_url" TEXT,
    "audio_url" TEXT,
    "audio_duration" INTEGER,
    "is_pinned" BOOLEAN NOT NULL DEFAULT false,
    "notify_push" BOOLEAN NOT NULL DEFAULT true,
    "published_at" TIMESTAMPTZ(6),
    "expires_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "announcements_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "announcement_user_states" (
    "id" UUID NOT NULL,
    "announcement_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "read_at" TIMESTAMPTZ(6),
    "hidden_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "announcement_user_states_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "sandha_plans" (
    "id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "name" VARCHAR(200) NOT NULL,
    "amount" DECIMAL(10,2) NOT NULL,
    "frequency" "SandhaFrequency" NOT NULL,
    "description" TEXT,
    "upi_id" VARCHAR(120),
    "payee_name" VARCHAR(120),
    "contact_phone" VARCHAR(20),
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "created_by" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "sandha_plans_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "sandha_plan_members" (
    "id" UUID NOT NULL,
    "plan_id" UUID NOT NULL,
    "user_id" UUID,
    "phone" VARCHAR(20) NOT NULL,
    "name" VARCHAR(100) NOT NULL,
    "auto_linked" BOOLEAN NOT NULL DEFAULT false,
    "linked_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "sandha_plan_members_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "sandha_payments" (
    "id" UUID NOT NULL,
    "plan_id" UUID NOT NULL,
    "user_id" UUID,
    "plan_member_id" UUID NOT NULL,
    "amount" DECIMAL(10,2) NOT NULL,
    "status" "PaymentStatus" NOT NULL DEFAULT 'PAID',
    "method" "PaymentMethod" NOT NULL DEFAULT 'CASH',
    "receipt_number" VARCHAR(50),
    "period_start" DATE NOT NULL,
    "period_end" DATE NOT NULL,
    "notes" TEXT,
    "proof_path" VARCHAR(500),
    "verified_at" TIMESTAMPTZ(6),
    "verified_by" UUID,
    "recorded_by" UUID NOT NULL,
    "paid_at" TIMESTAMPTZ(6) NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "sandha_payments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "notification_prefs" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "masjid_id" UUID NOT NULL,
    "all_announcements" BOOLEAN NOT NULL DEFAULT true,
    "prayer_changes" BOOLEAN NOT NULL DEFAULT true,
    "emergency_alerts" BOOLEAN NOT NULL DEFAULT true,
    "sandha_reminders" BOOLEAN NOT NULL DEFAULT true,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "notification_prefs_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "devices" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "fcm_token" VARCHAR(500) NOT NULL,
    "platform" "Platform" NOT NULL,
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "last_active_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "devices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "otp_verifications" (
    "id" UUID NOT NULL,
    "phone" VARCHAR(20) NOT NULL,
    "otp" VARCHAR(6) NOT NULL,
    "expires_at" TIMESTAMPTZ(6) NOT NULL,
    "is_used" BOOLEAN NOT NULL DEFAULT false,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "otp_verifications_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_phone_key" ON "users"("phone");

-- CreateIndex
CREATE INDEX "idx_users_phone" ON "users"("phone");

-- CreateIndex
CREATE INDEX "idx_support_requests_status_created" ON "support_requests"("status", "created_at");

-- CreateIndex
CREATE INDEX "idx_support_requests_phone_created" ON "support_requests"("phone", "created_at");

-- CreateIndex
CREATE UNIQUE INDEX "masjids_qr_token_key" ON "masjids"("qr_token");

-- CreateIndex
CREATE INDEX "idx_masjids_city" ON "masjids"("city");

-- CreateIndex
CREATE INDEX "idx_masjids_qr_token" ON "masjids"("qr_token");

-- CreateIndex
CREATE UNIQUE INDEX "roles_name_key" ON "roles"("name");

-- CreateIndex
CREATE INDEX "idx_masjid_admins_masjid" ON "masjid_admins"("masjid_id");

-- CreateIndex
CREATE UNIQUE INDEX "masjid_admins_user_id_masjid_id_role_id_key" ON "masjid_admins"("user_id", "masjid_id", "role_id");

-- CreateIndex
CREATE INDEX "idx_memberships_masjid" ON "memberships"("masjid_id");

-- CreateIndex
CREATE UNIQUE INDEX "memberships_user_id_masjid_id_key" ON "memberships"("user_id", "masjid_id");

-- CreateIndex
CREATE UNIQUE INDEX "prayer_times_masjid_id_date_key" ON "prayer_times"("masjid_id", "date");

-- CreateIndex
CREATE INDEX "idx_prayer_schedule_periods_dates" ON "prayer_schedule_periods"("masjid_id", "start_date", "end_date");

-- CreateIndex
CREATE UNIQUE INDEX "ramadan_day_schedules_masjid_id_date_key" ON "ramadan_day_schedules"("masjid_id", "date");

-- CreateIndex
CREATE INDEX "idx_special_schedules_dates" ON "special_schedules"("masjid_id", "start_date", "end_date");

-- CreateIndex
CREATE INDEX "idx_announcements_published" ON "announcements"("masjid_id", "published_at");

-- CreateIndex
CREATE INDEX "announcement_user_states_announcement_id_read_at_idx" ON "announcement_user_states"("announcement_id", "read_at");

-- CreateIndex
CREATE INDEX "announcement_user_states_user_id_hidden_at_idx" ON "announcement_user_states"("user_id", "hidden_at");

-- CreateIndex
CREATE UNIQUE INDEX "announcement_user_states_user_id_announcement_id_key" ON "announcement_user_states"("user_id", "announcement_id");

-- CreateIndex
CREATE INDEX "idx_sandha_plans_masjid" ON "sandha_plans"("masjid_id");

-- CreateIndex
CREATE INDEX "idx_sandha_plan_members_phone" ON "sandha_plan_members"("phone");

-- CreateIndex
CREATE UNIQUE INDEX "sandha_plan_members_plan_id_phone_key" ON "sandha_plan_members"("plan_id", "phone");

-- CreateIndex
CREATE INDEX "idx_sandha_payments_member_period" ON "sandha_payments"("plan_member_id", "period_start");

-- CreateIndex
CREATE INDEX "idx_sandha_payments_month_status" ON "sandha_payments"("plan_id", "period_start", "status");

-- CreateIndex
CREATE UNIQUE INDEX "notification_prefs_user_id_masjid_id_key" ON "notification_prefs"("user_id", "masjid_id");

-- CreateIndex
CREATE UNIQUE INDEX "devices_fcm_token_key" ON "devices"("fcm_token");

-- CreateIndex
CREATE INDEX "idx_devices_user" ON "devices"("user_id");

-- CreateIndex
CREATE INDEX "idx_otp_phone_used" ON "otp_verifications"("phone", "is_used");

-- AddForeignKey
ALTER TABLE "support_requests" ADD CONSTRAINT "support_requests_reviewed_by_fkey" FOREIGN KEY ("reviewed_by") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "masjids" ADD CONSTRAINT "masjids_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "masjid_admins" ADD CONSTRAINT "masjid_admins_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "masjid_admins" ADD CONSTRAINT "masjid_admins_role_id_fkey" FOREIGN KEY ("role_id") REFERENCES "roles"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "masjid_admins" ADD CONSTRAINT "masjid_admins_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "memberships" ADD CONSTRAINT "memberships_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "memberships" ADD CONSTRAINT "memberships_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "prayer_times" ADD CONSTRAINT "prayer_times_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "prayer_times" ADD CONSTRAINT "prayer_times_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "prayer_schedule_periods" ADD CONSTRAINT "prayer_schedule_periods_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "prayer_schedule_periods" ADD CONSTRAINT "prayer_schedule_periods_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ramadan_day_schedules" ADD CONSTRAINT "ramadan_day_schedules_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ramadan_day_schedules" ADD CONSTRAINT "ramadan_day_schedules_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "special_schedules" ADD CONSTRAINT "special_schedules_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "special_schedules" ADD CONSTRAINT "special_schedules_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "announcements" ADD CONSTRAINT "announcements_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "announcements" ADD CONSTRAINT "announcements_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "announcement_user_states" ADD CONSTRAINT "announcement_user_states_announcement_id_fkey" FOREIGN KEY ("announcement_id") REFERENCES "announcements"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "announcement_user_states" ADD CONSTRAINT "announcement_user_states_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_plans" ADD CONSTRAINT "sandha_plans_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_plans" ADD CONSTRAINT "sandha_plans_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_plan_members" ADD CONSTRAINT "sandha_plan_members_plan_id_fkey" FOREIGN KEY ("plan_id") REFERENCES "sandha_plans"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_plan_members" ADD CONSTRAINT "sandha_plan_members_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_payments" ADD CONSTRAINT "sandha_payments_plan_id_fkey" FOREIGN KEY ("plan_id") REFERENCES "sandha_plans"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_payments" ADD CONSTRAINT "sandha_payments_plan_member_id_fkey" FOREIGN KEY ("plan_member_id") REFERENCES "sandha_plan_members"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_payments" ADD CONSTRAINT "sandha_payments_recorded_by_fkey" FOREIGN KEY ("recorded_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_payments" ADD CONSTRAINT "sandha_payments_verified_by_fkey" FOREIGN KEY ("verified_by") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "sandha_payments" ADD CONSTRAINT "sandha_payments_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "notification_prefs" ADD CONSTRAINT "notification_prefs_masjid_id_fkey" FOREIGN KEY ("masjid_id") REFERENCES "masjids"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "notification_prefs" ADD CONSTRAINT "notification_prefs_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "devices" ADD CONSTRAINT "devices_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
