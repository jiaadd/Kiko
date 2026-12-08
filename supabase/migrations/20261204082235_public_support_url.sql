-- Public static support lives beside the existing legal documents.
-- Keep the configured contact and FAQs unchanged.
update private.support_settings
set support_url = 'https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/support'
where singleton = true;
