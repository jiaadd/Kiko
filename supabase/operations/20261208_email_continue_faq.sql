-- Data-only copy correction for the approved email Continue flow.
-- Preserve FAQ order, all other FAQ values and support settings.
begin;
do $operation$
declare
  old_body constant text := 'Use your email and password. A new email continues to explicit registration with password confirmation. Forgot password sends a recovery link; never share that link or your password.';
  new_body constant text := 'Enter your email and password, then tap Continue. An existing account signs in; a new email automatically creates an account using that password. New account passwords need at least 8 characters. Forgot password sends a recovery link; never share that link or your password.';
  current_faqs jsonb;
  account_count integer;
  current_body text;
begin
  select faqs into strict current_faqs from private.support_settings where singleton for update;
  select count(*), min(item->>'body') into account_count, current_body
    from jsonb_array_elements(current_faqs) item where item->>'id' = 'account';
  if account_count <> 1 or current_body is null or current_body not in (old_body, new_body) then
    raise exception 'Account FAQ changed; inspect before updating';
  end if;
  if current_body = old_body then
    update private.support_settings set faqs = (
      select jsonb_agg(case when item->>'id' = 'account'
        then jsonb_set(item, '{body}', to_jsonb(new_body)) else item end order by position)
      from jsonb_array_elements(current_faqs) with ordinality as entries(item, position)
    ) where singleton;
  end if;
end;
$operation$;
commit;

select item as account_faq from private.support_settings,
  lateral jsonb_array_elements(faqs) item where singleton and item->>'id' = 'account';
