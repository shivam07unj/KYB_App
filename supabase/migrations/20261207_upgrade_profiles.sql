-- Executable, idempotent SQL migration for public.profiles in Supabase.
-- Run in Supabase SQL Editor or via `supabase db push`.
-- Preserves all existing columns and user records.

alter table public.profiles
  add column if not exists target_weight_kg numeric(5,2),
  add column if not exists activity_level text default 'Moderately active',
  add column if not exists daily_steps_range text default '5,000–8,000',
  add column if not exists exercise_frequency integer,
  add column if not exists exercise_types jsonb not null default '[]'::jsonb,
  add column if not exists workout_duration integer,
  add column if not exists occupation_activity text,
  add column if not exists sleep_duration numeric(4,2),
  add column if not exists meals_per_day integer default 3,
  add column if not exists cuisine_preferences jsonb not null default '[]'::jsonb,
  add column if not exists food_intolerances jsonb not null default '[]'::jsonb,
  add column if not exists foods_to_avoid jsonb not null default '[]'::jsonb,
  add column if not exists dietary_restrictions jsonb not null default '[]'::jsonb,
  add column if not exists additional_food_preferences text default '',
  add column if not exists goal_type text default 'Weight maintenance',
  add column if not exists goal_pace text,
  add column if not exists goal_context text default '',
  add column if not exists strictness_label text default 'Balanced',
  add column if not exists onboarding_completed boolean not null default false,
  add column if not exists profile_updated_at timestamptz not null default now();

-- Safe constraints (idempotent)
alter table public.profiles drop constraint if exists profiles_target_weight_check;
alter table public.profiles
  add constraint profiles_target_weight_check
  check (target_weight_kg is null or (target_weight_kg >= 20 and target_weight_kg <= 400));

alter table public.profiles drop constraint if exists profiles_meals_per_day_check;
alter table public.profiles
  add constraint profiles_meals_per_day_check
  check (meals_per_day is null or (meals_per_day >= 1 and meals_per_day <= 10));

alter table public.profiles drop constraint if exists profiles_exercise_freq_check;
alter table public.profiles
  add constraint profiles_exercise_freq_check
  check (exercise_frequency is null or (exercise_frequency >= 0 and exercise_frequency <= 14));

alter table public.profiles drop constraint if exists profiles_workout_duration_check;
alter table public.profiles
  add constraint profiles_workout_duration_check
  check (workout_duration is null or (workout_duration >= 0 and workout_duration <= 480));

alter table public.profiles drop constraint if exists profiles_sleep_duration_check;
alter table public.profiles
  add constraint profiles_sleep_duration_check
  check (sleep_duration is null or (sleep_duration >= 1 and sleep_duration <= 24));

-- Backfill existing completed profiles without overwriting existing values
update public.profiles
set
  onboarding_completed = true,
  goal_type = coalesce(nullif(goal_type, ''), goal, 'Weight maintenance'),
  profile_updated_at = coalesce(profile_updated_at, created_at, now())
where name is not null
  and weight_kg is not null
  and height_cm is not null
  and onboarding_completed = false;

-- Auto-update profile_updated_at on every row update
create or replace function public.set_profiles_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.profile_updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row
execute function public.set_profiles_updated_at();

-- Strict per-user Row Level Security (authenticated users only for their own row)
alter table public.profiles enable row level security;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
  on public.profiles for select
  to authenticated
  using (auth.uid() = id);

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
  on public.profiles for insert
  to authenticated
  with check (auth.uid() = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "Users can delete own profile" on public.profiles;
create policy "Users can delete own profile"
  on public.profiles for delete
  to authenticated
  using (auth.uid() = id);

-- Verification query (check columns in information_schema)
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name = 'profiles'
order by ordinal_position;
