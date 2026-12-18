-- Per-account play volume for stickiness, conversion, and subscription forecasts.
-- Writes dated session_history rows (rounds + questions) and rolls lifetime
-- totals onto profiles. Game-config fields stay at table defaults.

-- session_history.difficulty is NOT NULL with no default; the app omits it.
alter table public.session_history
    alter column difficulty set default 'Tricky';

comment on table public.session_history is
    'Dated play log per account: rounds and questions for forecasting. Resume stays on-device.';

-- Keep a later upsert from shrinking counts (resume rebuilds a thin in-memory session).
create or replace function public.session_history_clamp_volume()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    if tg_op = 'UPDATE' then
        new.user_id := old.user_id;
        new.started_at := old.started_at;
        new.rounds_played := greatest(coalesce(old.rounds_played, 0), coalesce(new.rounds_played, 0));
        new.total_questions_answered := greatest(
            coalesce(old.total_questions_answered, 0),
            coalesce(new.total_questions_answered, 0)
        );
        new.total_questions_correct := greatest(
            coalesce(old.total_questions_correct, 0),
            coalesce(new.total_questions_correct, 0)
        );
        new.is_complete := coalesce(old.is_complete, false) or coalesce(new.is_complete, false);
    end if;
    return new;
end;
$$;

drop trigger if exists session_history_clamp_volume on public.session_history;
create trigger session_history_clamp_volume
    before update on public.session_history
    for each row execute function public.session_history_clamp_volume();

-- Roll volume onto profiles. Clients cannot PATCH these columns.
create or replace function public.session_history_apply_profile_volume()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    d_sessions integer := 0;
    d_rounds integer;
    d_answered integer;
    d_correct integer;
begin
    if tg_op = 'INSERT' then
        d_sessions := 1;
        d_rounds := coalesce(new.rounds_played, 0);
        d_answered := coalesce(new.total_questions_answered, 0);
        d_correct := coalesce(new.total_questions_correct, 0);
    else
        d_rounds := coalesce(new.rounds_played, 0) - coalesce(old.rounds_played, 0);
        d_answered := coalesce(new.total_questions_answered, 0) - coalesce(old.total_questions_answered, 0);
        d_correct := coalesce(new.total_questions_correct, 0) - coalesce(old.total_questions_correct, 0);
    end if;

    update public.profiles
    set
        total_sessions = coalesce(total_sessions, 0) + d_sessions,
        total_rounds = coalesce(total_rounds, 0) + d_rounds,
        total_questions_answered = coalesce(total_questions_answered, 0) + d_answered,
        total_questions_correct = coalesce(total_questions_correct, 0) + d_correct,
        updated_at = now()
    where id = new.user_id;

    return new;
end;
$$;

drop trigger if exists session_history_apply_profile_volume on public.session_history;
create trigger session_history_apply_profile_volume
    after insert or update on public.session_history
    for each row execute function public.session_history_apply_profile_volume();

revoke all on function public.session_history_clamp_volume() from public, anon, authenticated;
revoke all on function public.session_history_apply_profile_volume() from public, anon, authenticated;

grant select, insert, update on public.session_history to authenticated;

drop policy if exists "Users can update own sessions" on public.session_history;
create policy "Users can update own sessions"
    on public.session_history for update
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);

-- Forecast examples (run in the SQL editor):
--
-- Rounds and questions per user per week:
--   select user_id,
--          date_trunc('week', started_at) as week,
--          count(*) as sessions,
--          sum(rounds_played) as rounds,
--          sum(total_questions_answered) as questions
--   from public.session_history
--   group by 1, 2
--   order by 2 desc, 4 desc;
--
-- Returning users (played on more than one day):
--   select user_id
--   from public.session_history
--   group by user_id
--   having count(distinct started_at::date) > 1;
--
-- Play volume vs paid status:
--   select p.id, p.username, p.total_rounds, p.total_questions_answered,
--          s.free_round_used, s.product_id, s.status, s.purchased_rounds
--   from public.profiles p
--   left join public.subscriptions s on s.user_id = p.id
--   order by p.total_rounds desc;
