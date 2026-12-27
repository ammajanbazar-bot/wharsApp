-- Extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Enums for strict data integrity
CREATE TYPE bd_operator AS ENUM ('Grameenphone', 'Robi', 'Airtel', 'Banglalink', 'Teletalk', 'Unknown');
CREATE TYPE whatsapp_status AS ENUM ('unknown', 'valid', 'invalid', 'opted_out');
CREATE TYPE consent_status AS ENUM ('opted_in', 'pending', 'opted_out');
CREATE TYPE campaign_status AS ENUM ('draft', 'scheduled', 'running', 'paused', 'completed', 'stopped', 'failed');
CREATE TYPE message_status AS ENUM ('queued', 'sent', 'delivered', 'read', 'failed');

-- 1. users (Extends Supabase auth.users)
CREATE TABLE public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    role TEXT DEFAULT 'owner' CHECK (role IN ('owner', 'admin', 'staff')),
    company_name TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. whatsapp_integrations
CREATE TABLE public.whatsapp_integrations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    waba_id TEXT NOT NULL,
    phone_number_id TEXT NOT NULL,
    business_portfolio_id TEXT,
    display_phone_number TEXT,
    encrypted_access_token TEXT NOT NULL,
    webhook_verify_token TEXT NOT NULL,
    connection_status TEXT DEFAULT 'disconnected' CHECK (connection_status IN ('connected', 'disconnected', 'auth_failed')),
    webhook_active BOOLEAN DEFAULT FALSE,
    last_verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, phone_number_id)
);

-- 3. contact_imports
CREATE TABLE public.contact_imports (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    file_name TEXT NOT NULL,
    file_type TEXT CHECK (file_type IN ('csv', 'xlsx')),
    total_rows INT DEFAULT 0,
    valid_rows INT DEFAULT 0,
    duplicate_rows INT DEFAULT 0,
    invalid_rows INT DEFAULT 0,
    status TEXT DEFAULT 'processing' CHECK (status IN ('processing', 'completed', 'failed')),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. contacts
CREATE TABLE public.contacts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    phone_number TEXT NOT NULL,
    country_code TEXT DEFAULT '+880' NOT NULL,
    operator bd_operator NOT NULL DEFAULT 'Unknown',
    full_name TEXT,
    whatsapp_status whatsapp_status DEFAULT 'unknown',
    consent_status consent_status DEFAULT 'pending',
    contact_source TEXT DEFAULT 'manual',
    import_id UUID REFERENCES public.contact_imports(id) ON DELETE SET NULL,
    last_contact_date TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, phone_number)
);

-- 5. contact_consent
CREATE TABLE public.contact_consent (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    contact_id UUID NOT NULL REFERENCES public.contacts(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    status consent_status NOT NULL,
    source TEXT NOT NULL,
    proof_note TEXT,
    recorded_at TIMESTAMPTZ DEFAULT NOW()
);

-- 6. unsubscribe_list
CREATE TABLE public.unsubscribe_list (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    phone_number TEXT NOT NULL,
    reason TEXT DEFAULT 'user_requested_stop',
    unsubscribed_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, phone_number)
);

-- 7. message_templates
CREATE TABLE public.message_templates (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    meta_template_id TEXT,
    name TEXT NOT NULL,
    language TEXT DEFAULT 'bn',
    category TEXT CHECK (category IN ('MARKETING', 'UTILITY', 'AUTHENTICATION')),
    status TEXT DEFAULT 'PENDING' CHECK (status IN ('APPROVED', 'PENDING', 'REJECTED', 'PAUSED')),
    components JSONB NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, name, language)
);

-- 8. campaigns
CREATE TABLE public.campaigns (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    template_id UUID REFERENCES public.message_templates(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    target_operator bd_operator,
    status campaign_status DEFAULT 'draft',
    scheduled_at TIMESTAMPTZ,
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    total_recipients INT DEFAULT 0,
    sent_count INT DEFAULT 0,
    delivered_count INT DEFAULT 0,
    read_count INT DEFAULT 0,
    failed_count INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 9. campaign_contacts
CREATE TABLE public.campaign_contacts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    campaign_id UUID NOT NULL REFERENCES public.campaigns(id) ON DELETE CASCADE,
    contact_id UUID NOT NULL REFERENCES public.contacts(id) ON DELETE CASCADE,
    status message_status DEFAULT 'queued',
    template_variables JSONB,
    UNIQUE(campaign_id, contact_id)
);

-- 10. message_logs
CREATE TABLE public.message_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    campaign_id UUID REFERENCES public.campaigns(id) ON DELETE SET NULL,
    contact_id UUID NOT NULL REFERENCES public.contacts(id) ON DELETE CASCADE,
    wamid TEXT UNIQUE,
    direction TEXT CHECK (direction IN ('outbound', 'inbound')) DEFAULT 'outbound',
    status message_status DEFAULT 'queued',
    error_code TEXT,
    error_message TEXT,
    sent_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 11. webhook_events
CREATE TABLE public.webhook_events (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    event_type TEXT,
    payload JSONB NOT NULL,
    processed BOOLEAN DEFAULT FALSE,
    received_at TIMESTAMPTZ DEFAULT NOW()
);

-- 12. audit_logs
CREATE TABLE public.audit_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    entity_type TEXT,
    entity_id TEXT,
    ip_address TEXT,
    metadata JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Performance Indexes
CREATE INDEX idx_contacts_user_phone ON public.contacts(user_id, phone_number);
CREATE INDEX idx_contacts_operator ON public.contacts(user_id, operator);
CREATE INDEX idx_contacts_consent ON public.contacts(user_id, consent_status);
CREATE INDEX idx_contacts_wa_status ON public.contacts(user_id, whatsapp_status);
CREATE INDEX idx_message_logs_campaign ON public.message_logs(campaign_id, status);
CREATE INDEX idx_message_logs_wamid ON public.message_logs(wamid);
CREATE INDEX idx_campaigns_user_status ON public.campaigns(user_id, status);

-- Enable Row Level Security (RLS)
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_integrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contact_imports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contact_consent ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.unsubscribe_list ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.message_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaigns ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaign_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.message_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.webhook_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- RLS Policies
CREATE POLICY "Users manage own profile" ON public.users FOR ALL USING (auth.uid() = id);
CREATE POLICY "Users manage own contacts" ON public.contacts FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own integrations" ON public.whatsapp_integrations FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own imports" ON public.contact_imports FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own consent" ON public.contact_consent FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own unsubscribes" ON public.unsubscribe_list FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own templates" ON public.message_templates FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own campaigns" ON public.campaigns FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own logs" ON public.message_logs FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users view own audit logs" ON public.audit_logs FOR SELECT USING (auth.uid() = user_id);
