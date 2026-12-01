SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN key SET (pg_attver=129961448);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN value SET (pg_attver=129961448);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN created_at SET (pg_attver=129961448);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN updated_at SET (pg_attver=129961448);


--
-- Name: base_sign_in_completion_receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.base_sign_in_completion_receipts (
    id bigint NOT NULL,
    completion_id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    committed_at timestamp with time zone NOT NULL,
    CONSTRAINT base_sign_in_finite_commit_time CHECK (isfinite(committed_at))
);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN id SET (pg_attver=38932292664);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN completion_id SET (pg_attver=38932292664);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN rp_session_id SET (pg_attver=38932292664);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN committed_at SET (pg_attver=38932292664);


--
-- Name: base_sign_in_completion_receipts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.base_sign_in_completion_receipts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: base_sign_in_completion_receipts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.base_sign_in_completion_receipts_id_seq OWNED BY public.base_sign_in_completion_receipts.id;


--
-- Name: base_sign_in_completions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.base_sign_in_completions (
    id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    login_attempt_id uuid NOT NULL,
    reservation_public_id character varying NOT NULL,
    subject_ref character varying NOT NULL,
    browser_reference_digest bytea NOT NULL,
    state character varying NOT NULL,
    deadline_at timestamp with time zone NOT NULL,
    revision bigint DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT base_sign_in_browser_digest_size CHECK ((octet_length(browser_reference_digest) = 32)),
    CONSTRAINT base_sign_in_finite_deadline CHECK (isfinite(deadline_at)),
    CONSTRAINT base_sign_in_revision CHECK ((revision >= 0)),
    CONSTRAINT base_sign_in_state CHECK (((state)::text = ANY ((ARRAY['review'::character varying, 'selection'::character varying, 'activating'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying])::text[])))
);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN id SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN public_id SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN login_attempt_id SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN reservation_public_id SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN subject_ref SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN browser_reference_digest SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN state SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN deadline_at SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN revision SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN created_at SET (pg_attver=38932199592);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN updated_at SET (pg_attver=38932199592);


--
-- Name: base_sign_in_completions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.base_sign_in_completions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: base_sign_in_completions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.base_sign_in_completions_id_seq OWNED BY public.base_sign_in_completions.id;


--
-- Name: base_sign_in_staging; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.base_sign_in_staging (
    id bigint NOT NULL,
    completion_id bigint NOT NULL,
    review_values jsonb DEFAULT '{}'::jsonb NOT NULL,
    selection jsonb DEFAULT '[]'::jsonb NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT base_sign_in_review_values CHECK ((jsonb_typeof(review_values) = 'object'::text)),
    CONSTRAINT base_sign_in_selection CHECK ((jsonb_typeof(selection) = 'array'::text))
);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN id SET (pg_attver=38932254672);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN completion_id SET (pg_attver=38932254672);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN review_values SET (pg_attver=38932254672);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN selection SET (pg_attver=38932254672);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN created_at SET (pg_attver=38932254672);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN updated_at SET (pg_attver=38932254672);


--
-- Name: base_sign_in_staging_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.base_sign_in_staging_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: base_sign_in_staging_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.base_sign_in_staging_id_seq OWNED BY public.base_sign_in_staging.id;


--
-- Name: rp_base_org_session_avatar_selections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_base_org_session_avatar_selections (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    avatar_public_id character varying(21) NOT NULL,
    selected_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_avatar_selection_public_id CHECK ((char_length((avatar_public_id)::text) = 21))
);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN id SET (pg_attver=130615600);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN rp_session_id SET (pg_attver=130626256);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN avatar_public_id SET (pg_attver=130626880);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN selected_at SET (pg_attver=130627504);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN created_at SET (pg_attver=130628120);
ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN updated_at SET (pg_attver=130628552);


--
-- Name: rp_base_org_session_avatar_selections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_base_org_session_avatar_selections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_base_org_session_avatar_selections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_base_org_session_avatar_selections_id_seq OWNED BY public.rp_base_org_session_avatar_selections.id;


--
-- Name: rp_base_org_session_selections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_base_org_session_selections (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    persona_public_id character varying(21) CONSTRAINT rp_base_org_session_selections_account_public_id_not_null NOT NULL,
    organization_public_id character varying(21) NOT NULL,
    organization_unit_public_id character varying(21) CONSTRAINT rp_base_org_session_selecti_organization_unit_public_i_not_null NOT NULL,
    selected_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_selection_public_ids CHECK (((char_length((persona_public_id)::text) = 21) AND (char_length((organization_public_id)::text) = 21) AND (char_length((organization_unit_public_id)::text) = 21)))
);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN id SET (pg_attver=130554840);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN rp_session_id SET (pg_attver=130563448);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN persona_public_id SET (pg_attver=130564072);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN organization_public_id SET (pg_attver=130564720);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN organization_unit_public_id SET (pg_attver=130565352);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN selected_at SET (pg_attver=130565984);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN created_at SET (pg_attver=130566600);
ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN updated_at SET (pg_attver=130567032);


--
-- Name: rp_base_org_session_selections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_base_org_session_selections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_base_org_session_selections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_base_org_session_selections_id_seq OWNED BY public.rp_base_org_session_selections.id;


--
-- Name: rp_consumed_id_token_jtis; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_consumed_id_token_jtis (
    id bigint NOT NULL,
    jti_digest character varying(64) NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_consumed_id_token_jtis_digest CHECK (((jti_digest)::text ~ '^[0-9a-f]{64}$'::text))
);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN id SET (pg_attver=130681520);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN jti_digest SET (pg_attver=130681520);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN expires_at SET (pg_attver=130681520);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN created_at SET (pg_attver=130681520);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN updated_at SET (pg_attver=130681520);


--
-- Name: rp_consumed_id_token_jtis_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_consumed_id_token_jtis_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_consumed_id_token_jtis_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_consumed_id_token_jtis_id_seq OWNED BY public.rp_consumed_id_token_jtis.id;


--
-- Name: rp_event_receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_event_receipts (
    id bigint NOT NULL,
    op_session_binding_id bigint NOT NULL,
    issuer character varying(255) NOT NULL,
    realm character varying(3) NOT NULL,
    client_id character varying(64) NOT NULL,
    event_type character varying(64) NOT NULL,
    jti_digest bytea NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    committed_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_event_receipts_cell CHECK ((((realm)::text = 'org'::text) AND ((client_id)::text = 'base-org-ww'::text)))
);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN id SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN op_session_binding_id SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN issuer SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN realm SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN client_id SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN event_type SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN jti_digest SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN expires_at SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN committed_at SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN created_at SET (pg_attver=130149168);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN updated_at SET (pg_attver=130149168);


--
-- Name: rp_event_receipts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_event_receipts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_event_receipts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_event_receipts_id_seq OWNED BY public.rp_event_receipts.id;


--
-- Name: rp_identity_bindings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_identity_bindings (
    id bigint NOT NULL,
    principal_id bigint NOT NULL,
    issuer character varying(255) NOT NULL,
    realm character varying(3) NOT NULL,
    client_id character varying(64) NOT NULL,
    subject character varying(255) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_identity_bindings_cell CHECK ((((realm)::text = 'org'::text) AND ((client_id)::text = 'base-org-ww'::text)))
);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN id SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN principal_id SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN issuer SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN realm SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN client_id SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN subject SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN created_at SET (pg_attver=130000128);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN updated_at SET (pg_attver=130000128);


--
-- Name: rp_identity_bindings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_identity_bindings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_identity_bindings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_identity_bindings_id_seq OWNED BY public.rp_identity_bindings.id;


--
-- Name: rp_login_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_login_attempts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    handle_digest bytea NOT NULL,
    state_digest bytea NOT NULL,
    client_id character varying(64) NOT NULL,
    issuer character varying(255) NOT NULL,
    nonce character varying(128) NOT NULL,
    verifier text NOT NULL,
    sender_key_version character varying(255) NOT NULL,
    dpop_jkt character varying(128) NOT NULL,
    return_path character varying(2048) NOT NULL,
    status character varying(16) NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_login_attempt_expiry CHECK ((expires_at > created_at)),
    CONSTRAINT chk_rp_login_attempt_handle_digest CHECK ((octet_length(handle_digest) = 32)),
    CONSTRAINT chk_rp_login_attempt_state_digest CHECK ((octet_length(state_digest) = 32)),
    CONSTRAINT chk_rp_login_attempt_status CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'exchanging'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying, 'failed'::character varying])::text[])))
);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN id SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN handle_digest SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN state_digest SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN client_id SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN issuer SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN nonce SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN verifier SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN sender_key_version SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN dpop_jkt SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN return_path SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN status SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN expires_at SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN created_at SET (pg_attver=3024411584);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN updated_at SET (pg_attver=3024411584);


--
-- Name: rp_op_session_bindings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_op_session_bindings (
    id bigint NOT NULL,
    identity_binding_id bigint,
    issuer character varying(255) NOT NULL,
    realm character varying(3) NOT NULL,
    client_id character varying(64) NOT NULL,
    sid character varying(255) NOT NULL,
    revoked_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_op_session_bindings_cell CHECK ((((realm)::text = 'org'::text) AND ((client_id)::text = 'base-org-ww'::text)))
);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN id SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN identity_binding_id SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN issuer SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN realm SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN client_id SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN sid SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN revoked_at SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN created_at SET (pg_attver=130028336);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN updated_at SET (pg_attver=130028336);


--
-- Name: rp_op_session_bindings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_op_session_bindings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_op_session_bindings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_op_session_bindings_id_seq OWNED BY public.rp_op_session_bindings.id;


--
-- Name: rp_op_session_tombstones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_op_session_tombstones (
    issuer text NOT NULL,
    realm text NOT NULL,
    client_id text NOT NULL,
    sid text NOT NULL,
    revoked_at timestamp with time zone NOT NULL
);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN issuer SET (pg_attver=3024665216);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN realm SET (pg_attver=3024665216);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN client_id SET (pg_attver=3024665216);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN sid SET (pg_attver=3024665216);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN revoked_at SET (pg_attver=3024665216);


--
-- Name: rp_principals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_principals (
    id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    disabled_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_principals_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN id SET (pg_attver=129982600);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN public_id SET (pg_attver=129982600);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN disabled_at SET (pg_attver=129982600);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN created_at SET (pg_attver=129982600);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN updated_at SET (pg_attver=129982600);


--
-- Name: rp_principals_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_principals_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_principals_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_principals_id_seq OWNED BY public.rp_principals.id;


--
-- Name: rp_session_authentication_evidences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_session_authentication_evidences (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    acr character varying(255) NOT NULL,
    amr jsonb NOT NULL,
    auth_time bigint NOT NULL,
    id_token_jti_digest character varying(64) CONSTRAINT rp_session_authentication_evidence_id_token_jti_digest_not_null NOT NULL,
    authentication_context character varying(16) DEFAULT 'normal'::character varying CONSTRAINT rp_session_authentication_evide_authentication_context_not_null NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_session_authentication_evidence_amr CHECK (
CASE
    WHEN (jsonb_typeof(amr) = 'array'::text) THEN (jsonb_array_length(amr) > 0)
    ELSE false
END),
    CONSTRAINT chk_rp_session_authentication_evidence_auth_time CHECK ((auth_time > 0)),
    CONSTRAINT chk_rp_session_authentication_evidence_context CHECK (((authentication_context)::text = 'normal'::text)),
    CONSTRAINT chk_rp_session_authentication_evidence_jti_digest CHECK (((id_token_jti_digest)::text ~ '^[0-9a-f]{64}$'::text))
);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN id SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN rp_session_id SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN acr SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN amr SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN auth_time SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN id_token_jti_digest SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN authentication_context SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN created_at SET (pg_attver=130705080);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN updated_at SET (pg_attver=130705080);


--
-- Name: rp_session_authentication_evidences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_session_authentication_evidences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_session_authentication_evidences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_session_authentication_evidences_id_seq OWNED BY public.rp_session_authentication_evidences.id;


--
-- Name: rp_session_refresh_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_session_refresh_tokens (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    refresh_token text NOT NULL,
    refresh_expires_at timestamp with time zone NOT NULL
);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN id SET (pg_attver=6724728488);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN rp_session_id SET (pg_attver=6724728488);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN refresh_token SET (pg_attver=6724728488);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN refresh_expires_at SET (pg_attver=6724728488);


--
-- Name: rp_session_refresh_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_session_refresh_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_session_refresh_tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_session_refresh_tokens_id_seq OWNED BY public.rp_session_refresh_tokens.id;


--
-- Name: rp_session_step_up_evidences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_session_step_up_evidences (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    rp_step_up_state_id bigint NOT NULL,
    acr character varying(255) NOT NULL,
    amr jsonb NOT NULL,
    auth_time bigint NOT NULL,
    id_token_jti_digest character varying(64) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_step_up_evidence_acr CHECK (((acr)::text = 'https://visa.umaxica.app/acr/reauthentication'::text)),
    CONSTRAINT chk_rp_step_up_evidence_amr CHECK (
CASE
    WHEN (jsonb_typeof(amr) = 'array'::text) THEN (jsonb_array_length(amr) > 0)
    ELSE false
END),
    CONSTRAINT chk_rp_step_up_evidence_auth_time CHECK ((auth_time > 0)),
    CONSTRAINT chk_rp_step_up_evidence_jti CHECK (((id_token_jti_digest)::text ~ '^[0-9a-f]{64}$'::text))
);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN id SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN rp_session_id SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN rp_step_up_state_id SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN acr SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN amr SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN auth_time SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN id_token_jti_digest SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN created_at SET (pg_attver=12158423808);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN updated_at SET (pg_attver=12158423808);


--
-- Name: rp_session_step_up_evidences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_session_step_up_evidences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_session_step_up_evidences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_session_step_up_evidences_id_seq OWNED BY public.rp_session_step_up_evidences.id;


--
-- Name: rp_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_sessions (
    id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    op_session_binding_id bigint NOT NULL,
    absolute_expires_at timestamp(6) with time zone NOT NULL,
    revoked_at timestamp(6) with time zone,
    installed_generation bigint DEFAULT 0 NOT NULL,
    current_access_jti_digest character varying(64),
    current_access_expires_at timestamp(6) with time zone,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    logout_id_token_hint text DEFAULT ''::text NOT NULL,
    visa_status_valid_until timestamp(6) with time zone DEFAULT '1970-01-01 00:00:00+00'::timestamp with time zone NOT NULL,
    CONSTRAINT chk_rp_base_org_sessions_shape CHECK ((installed_generation >= 0)),
    CONSTRAINT chk_rp_sessions_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN id SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN public_id SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN op_session_binding_id SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN absolute_expires_at SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN revoked_at SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN installed_generation SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN current_access_jti_digest SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN current_access_expires_at SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN created_at SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN updated_at SET (pg_attver=130056272);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN logout_id_token_hint SET (pg_attver=6568487488);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN visa_status_valid_until SET (pg_attver=6568532600);


--
-- Name: rp_sessions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_sessions_id_seq OWNED BY public.rp_sessions.id;


--
-- Name: rp_step_up_audit_outbox_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_audit_outbox_attempts (
    id bigint NOT NULL,
    outbox_id bigint NOT NULL,
    attempt_number integer NOT NULL,
    attempted_at timestamp(6) with time zone NOT NULL,
    outcome character varying(16) NOT NULL,
    failure_code character varying(64) NOT NULL,
    CONSTRAINT chk_rp_step_up_attempt_failure_codes CHECK (((failure_code)::text = ANY ((ARRAY['none'::character varying, 'chronicle_unavailable'::character varying, 'retention_policy_missing'::character varying, 'event_identity_conflict'::character varying, 'chronicle_record_invalid'::character varying, 'delivery_failed'::character varying])::text[]))),
    CONSTRAINT chk_rp_step_up_audit_attempt_failure CHECK ((length((failure_code)::text) > 0)),
    CONSTRAINT chk_rp_step_up_audit_attempt_number CHECK ((attempt_number > 0)),
    CONSTRAINT chk_rp_step_up_audit_attempt_outcome CHECK (((outcome)::text = ANY ((ARRAY['delivered'::character varying, 'failed'::character varying])::text[]))),
    CONSTRAINT chk_rp_step_up_delivered_failure_none CHECK ((((outcome)::text <> 'delivered'::text) OR ((failure_code)::text = 'none'::text)))
);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN id SET (pg_attver=130473104);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN outbox_id SET (pg_attver=130473104);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN attempt_number SET (pg_attver=130473104);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN attempted_at SET (pg_attver=130473104);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN outcome SET (pg_attver=130473104);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN failure_code SET (pg_attver=130473104);


--
-- Name: rp_step_up_audit_outbox_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_audit_outbox_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_audit_outbox_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_audit_outbox_attempts_id_seq OWNED BY public.rp_step_up_audit_outbox_attempts.id;


--
-- Name: rp_step_up_audit_outbox_delivery_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_audit_outbox_delivery_states (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_delivery_states ALTER COLUMN id SET (pg_attver=130405528);


--
-- Name: rp_step_up_audit_outbox_delivery_states_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_audit_outbox_delivery_states_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_audit_outbox_delivery_states_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_audit_outbox_delivery_states_id_seq OWNED BY public.rp_step_up_audit_outbox_delivery_states.id;


--
-- Name: rp_step_up_audit_outboxes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_audit_outboxes (
    id bigint NOT NULL,
    event_uuid uuid NOT NULL,
    event_type character varying(64) NOT NULL,
    realm character varying(3) NOT NULL,
    client_id character varying(64) NOT NULL,
    subject_ref character varying(255) NOT NULL,
    context_ref character varying(21) NOT NULL,
    reason_code character varying(64) NOT NULL,
    payload jsonb NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    delivery_state_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_step_up_audit_event CHECK (((event_type)::text = ANY ((ARRAY['step_up.requested'::character varying, 'step_up.committed'::character varying, 'step_up.installed'::character varying, 'step_up.cancelled'::character varying, 'step_up.expired'::character varying, 'step_up.failed'::character varying, 'step_up.refused'::character varying, 'step_up.indeterminate'::character varying, 'step_up.attempt_rejected'::character varying])::text[]))),
    CONSTRAINT chk_rp_step_up_audit_payload CHECK (((jsonb_typeof(payload) = 'object'::text) AND ((((event_type)::text = 'step_up.requested'::text) AND (payload ?& ARRAY['rp_state_ref'::text, 'return_target_kind'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'return_target_kind'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.committed'::text) AND (payload ?& ARRAY['op_context_ref'::text, 'grant_ref'::text, 'verified_method'::text, 'auth_time'::text]) AND ((payload - ARRAY['op_context_ref'::text, 'grant_ref'::text, 'verified_method'::text, 'auth_time'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.installed'::text) AND (payload ?& ARRAY['rp_state_ref'::text, 'grant_ref'::text, 'installed_generation'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'grant_ref'::text, 'installed_generation'::text]) = '{}'::jsonb)) OR (((event_type)::text = ANY ((ARRAY['step_up.cancelled'::character varying, 'step_up.expired'::character varying])::text[])) AND ((payload ? 'op_context_ref'::text) <> (payload ? 'rp_state_ref'::text)) AND ((payload - ARRAY['op_context_ref'::text, 'rp_state_ref'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.failed'::text) AND (payload ?& ARRAY['op_context_ref'::text, 'failure_code'::text]) AND ((payload - ARRAY['op_context_ref'::text, 'failure_code'::text]) = '{}'::jsonb)) OR (((event_type)::text = ANY ((ARRAY['step_up.refused'::character varying, 'step_up.indeterminate'::character varying])::text[])) AND (payload ?& ARRAY['rp_state_ref'::text, 'failure_code'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'failure_code'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.attempt_rejected'::text) AND (payload ?& ARRAY['context_ref'::text, 'rejection_code'::text]) AND ((payload - ARRAY['context_ref'::text, 'rejection_code'::text]) = '{}'::jsonb))))),
    CONSTRAINT chk_rp_step_up_audit_payload_codes CHECK (((((event_type)::text <> 'step_up.failed'::text) OR (COALESCE((payload ->> 'failure_code'::text), ''::text) = ANY (ARRAY['binding_mismatch'::text, 'expectation_mismatch'::text, 'policy_refused'::text, 'unsatisfiable_class'::text]))) AND (((event_type)::text <> ALL ((ARRAY['step_up.refused'::character varying, 'step_up.indeterminate'::character varying])::text[])) OR (COALESCE((payload ->> 'failure_code'::text), ''::text) = ANY (ARRAY['op_error'::text, 'generation_superseded'::text, 'session_invalid'::text, 'exchange_timeout'::text, 'dispatch_deadline_passed'::text]))) AND (((event_type)::text <> 'step_up.attempt_rejected'::text) OR (COALESCE((payload ->> 'rejection_code'::text), ''::text) = ANY (ARRAY['foreign_browser'::text, 'state_mismatch'::text, 'duplicate_callback'::text]))))),
    CONSTRAINT chk_rp_step_up_audit_realm CHECK (((realm)::text = 'ORG'::text)),
    CONSTRAINT chk_rp_step_up_audit_reason CHECK ((length((reason_code)::text) > 0)),
    CONSTRAINT chk_rp_step_up_audit_reason_codes CHECK (((reason_code)::text = ANY ((ARRAY['requested'::character varying, 'dispatch_started'::character varying, 'completed'::character varying, 'user_cancelled'::character varying, 'expired'::character varying, 'binding_mismatch'::character varying, 'expectation_mismatch'::character varying, 'policy_refused'::character varying, 'unsatisfiable_class'::character varying, 'op_error'::character varying, 'generation_superseded'::character varying, 'session_invalid'::character varying, 'exchange_timeout'::character varying, 'dispatch_deadline_passed'::character varying, 'foreign_browser'::character varying, 'state_mismatch'::character varying, 'duplicate_callback'::character varying])::text[])))
);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN id SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN event_uuid SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN event_type SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN realm SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN client_id SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN subject_ref SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN context_ref SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN reason_code SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN payload SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN occurred_at SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN delivery_state_id SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN created_at SET (pg_attver=130417952);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN updated_at SET (pg_attver=130417952);


--
-- Name: rp_step_up_audit_outboxes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_audit_outboxes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_audit_outboxes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_audit_outboxes_id_seq OWNED BY public.rp_step_up_audit_outboxes.id;


--
-- Name: rp_step_up_state_statuses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_state_statuses (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.rp_step_up_state_statuses ALTER COLUMN id SET (pg_attver=130301064);


--
-- Name: rp_step_up_state_statuses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_state_statuses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_state_statuses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_state_statuses_id_seq OWNED BY public.rp_step_up_state_statuses.id;


--
-- Name: rp_step_up_state_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_state_transitions (
    id bigint NOT NULL,
    owner_id bigint NOT NULL,
    from_state_id bigint NOT NULL,
    to_state_id bigint NOT NULL,
    reason_code character varying(64) NOT NULL,
    occurred_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_step_up_transition_reason CHECK (((reason_code)::text = ANY ((ARRAY['requested'::character varying, 'dispatch_started'::character varying, 'completed'::character varying, 'user_cancelled'::character varying, 'expired'::character varying, 'binding_mismatch'::character varying, 'expectation_mismatch'::character varying, 'policy_refused'::character varying, 'unsatisfiable_class'::character varying, 'op_error'::character varying, 'generation_superseded'::character varying, 'session_invalid'::character varying, 'exchange_timeout'::character varying, 'dispatch_deadline_passed'::character varying, 'foreign_browser'::character varying, 'state_mismatch'::character varying, 'duplicate_callback'::character varying])::text[])))
);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN id SET (pg_attver=130369352);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN owner_id SET (pg_attver=130369352);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN from_state_id SET (pg_attver=130369352);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN to_state_id SET (pg_attver=130369352);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN reason_code SET (pg_attver=130369352);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN occurred_at SET (pg_attver=130369352);


--
-- Name: rp_step_up_state_transitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_state_transitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_state_transitions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_state_transitions_id_seq OWNED BY public.rp_step_up_state_transitions.id;


--
-- Name: rp_step_up_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_step_up_states (
    id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    rp_session_id bigint NOT NULL,
    state_digest character varying(64) NOT NULL,
    browser_binding_digest character varying(64) NOT NULL,
    nonce_digest character varying(64) NOT NULL,
    pkce_challenge character varying(128) NOT NULL,
    pkce_verifier_ciphertext text NOT NULL,
    issuer character varying(255) NOT NULL,
    realm character varying(3) NOT NULL,
    client_id character varying(64) NOT NULL,
    return_target character varying(512) NOT NULL,
    initiating_generation bigint NOT NULL,
    state_id bigint NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_step_up_state_generation CHECK ((initiating_generation >= 0)),
    CONSTRAINT chk_rp_step_up_states_realm CHECK (((realm)::text = 'ORG'::text))
);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN id SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN public_id SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN rp_session_id SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN state_digest SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN browser_binding_digest SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN nonce_digest SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN pkce_challenge SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN pkce_verifier_ciphertext SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN issuer SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN realm SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN client_id SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN return_target SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN initiating_generation SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN state_id SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN expires_at SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN created_at SET (pg_attver=130313416);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN updated_at SET (pg_attver=130313416);


--
-- Name: rp_step_up_states_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_step_up_states_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_step_up_states_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_step_up_states_id_seq OWNED BY public.rp_step_up_states.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);
ALTER TABLE ONLY public.schema_migrations ALTER COLUMN version SET (pg_attver=129946712);


--
-- Name: base_sign_in_completion_receipts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN id SET DEFAULT nextval('public.base_sign_in_completion_receipts_id_seq'::regclass);


--
-- Name: base_sign_in_completions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN id SET DEFAULT nextval('public.base_sign_in_completions_id_seq'::regclass);


--
-- Name: base_sign_in_staging id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN id SET DEFAULT nextval('public.base_sign_in_staging_id_seq'::regclass);


--
-- Name: rp_base_org_session_avatar_selections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_avatar_selections ALTER COLUMN id SET DEFAULT nextval('public.rp_base_org_session_avatar_selections_id_seq'::regclass);


--
-- Name: rp_base_org_session_selections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_selections ALTER COLUMN id SET DEFAULT nextval('public.rp_base_org_session_selections_id_seq'::regclass);


--
-- Name: rp_consumed_id_token_jtis id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN id SET DEFAULT nextval('public.rp_consumed_id_token_jtis_id_seq'::regclass);


--
-- Name: rp_event_receipts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN id SET DEFAULT nextval('public.rp_event_receipts_id_seq'::regclass);


--
-- Name: rp_identity_bindings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN id SET DEFAULT nextval('public.rp_identity_bindings_id_seq'::regclass);


--
-- Name: rp_op_session_bindings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN id SET DEFAULT nextval('public.rp_op_session_bindings_id_seq'::regclass);


--
-- Name: rp_principals id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_principals ALTER COLUMN id SET DEFAULT nextval('public.rp_principals_id_seq'::regclass);


--
-- Name: rp_session_authentication_evidences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN id SET DEFAULT nextval('public.rp_session_authentication_evidences_id_seq'::regclass);


--
-- Name: rp_session_refresh_tokens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN id SET DEFAULT nextval('public.rp_session_refresh_tokens_id_seq'::regclass);


--
-- Name: rp_session_step_up_evidences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN id SET DEFAULT nextval('public.rp_session_step_up_evidences_id_seq'::regclass);


--
-- Name: rp_sessions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_sessions ALTER COLUMN id SET DEFAULT nextval('public.rp_sessions_id_seq'::regclass);


--
-- Name: rp_step_up_audit_outbox_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_audit_outbox_attempts_id_seq'::regclass);


--
-- Name: rp_step_up_audit_outbox_delivery_states id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outbox_delivery_states ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_audit_outbox_delivery_states_id_seq'::regclass);


--
-- Name: rp_step_up_audit_outboxes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_audit_outboxes_id_seq'::regclass);


--
-- Name: rp_step_up_state_statuses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_statuses ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_state_statuses_id_seq'::regclass);


--
-- Name: rp_step_up_state_transitions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_state_transitions_id_seq'::regclass);


--
-- Name: rp_step_up_states id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN id SET DEFAULT nextval('public.rp_step_up_states_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: base_sign_in_completion_receipts base_sign_in_completion_receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completion_receipts
    ADD CONSTRAINT base_sign_in_completion_receipts_pkey PRIMARY KEY (id);


--
-- Name: base_sign_in_completions base_sign_in_completions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completions
    ADD CONSTRAINT base_sign_in_completions_pkey PRIMARY KEY (id);


--
-- Name: base_sign_in_staging base_sign_in_staging_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_staging
    ADD CONSTRAINT base_sign_in_staging_pkey PRIMARY KEY (id);


--
-- Name: rp_base_org_session_avatar_selections rp_base_org_session_avatar_selections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_avatar_selections
    ADD CONSTRAINT rp_base_org_session_avatar_selections_pkey PRIMARY KEY (id);


--
-- Name: rp_base_org_session_selections rp_base_org_session_selections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_selections
    ADD CONSTRAINT rp_base_org_session_selections_pkey PRIMARY KEY (id);


--
-- Name: rp_consumed_id_token_jtis rp_consumed_id_token_jtis_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_consumed_id_token_jtis
    ADD CONSTRAINT rp_consumed_id_token_jtis_pkey PRIMARY KEY (id);


--
-- Name: rp_event_receipts rp_event_receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_event_receipts
    ADD CONSTRAINT rp_event_receipts_pkey PRIMARY KEY (id);


--
-- Name: rp_identity_bindings rp_identity_bindings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_identity_bindings
    ADD CONSTRAINT rp_identity_bindings_pkey PRIMARY KEY (id);


--
-- Name: rp_login_attempts rp_login_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_login_attempts
    ADD CONSTRAINT rp_login_attempts_pkey PRIMARY KEY (id);


--
-- Name: rp_op_session_bindings rp_op_session_bindings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_op_session_bindings
    ADD CONSTRAINT rp_op_session_bindings_pkey PRIMARY KEY (id);


--
-- Name: rp_op_session_tombstones rp_op_session_tombstones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_op_session_tombstones
    ADD CONSTRAINT rp_op_session_tombstones_pkey PRIMARY KEY (issuer, realm, client_id, sid);


--
-- Name: rp_principals rp_principals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_principals
    ADD CONSTRAINT rp_principals_pkey PRIMARY KEY (id);


--
-- Name: rp_session_authentication_evidences rp_session_authentication_evidences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_authentication_evidences
    ADD CONSTRAINT rp_session_authentication_evidences_pkey PRIMARY KEY (id);


--
-- Name: rp_session_refresh_tokens rp_session_refresh_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_refresh_tokens
    ADD CONSTRAINT rp_session_refresh_tokens_pkey PRIMARY KEY (id);


--
-- Name: rp_session_step_up_evidences rp_session_step_up_evidences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_step_up_evidences
    ADD CONSTRAINT rp_session_step_up_evidences_pkey PRIMARY KEY (id);


--
-- Name: rp_sessions rp_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_sessions
    ADD CONSTRAINT rp_sessions_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_audit_outbox_attempts rp_step_up_audit_outbox_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts
    ADD CONSTRAINT rp_step_up_audit_outbox_attempts_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_audit_outbox_delivery_states rp_step_up_audit_outbox_delivery_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outbox_delivery_states
    ADD CONSTRAINT rp_step_up_audit_outbox_delivery_states_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_audit_outboxes rp_step_up_audit_outboxes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outboxes
    ADD CONSTRAINT rp_step_up_audit_outboxes_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_state_statuses rp_step_up_state_statuses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_statuses
    ADD CONSTRAINT rp_step_up_state_statuses_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_state_transitions rp_step_up_state_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_transitions
    ADD CONSTRAINT rp_step_up_state_transitions_pkey PRIMARY KEY (id);


--
-- Name: rp_step_up_states rp_step_up_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_states
    ADD CONSTRAINT rp_step_up_states_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: idx_rp_base_org_avatar_selection_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_avatar_selection_session ON public.rp_base_org_session_avatar_selections USING btree (rp_session_id);


--
-- Name: idx_rp_base_org_event_receipts_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_event_receipts_identity ON public.rp_event_receipts USING btree (issuer, realm, client_id, event_type, jti_digest);


--
-- Name: idx_rp_base_org_identity_bindings_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_identity_bindings_identity ON public.rp_identity_bindings USING btree (issuer, realm, client_id, subject);


--
-- Name: idx_rp_base_org_op_session_bindings_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_op_session_bindings_identity ON public.rp_op_session_bindings USING btree (issuer, realm, client_id, sid);


--
-- Name: idx_rp_base_org_principals_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_principals_public_id ON public.rp_principals USING btree (public_id);


--
-- Name: idx_rp_base_org_selection_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_selection_session ON public.rp_base_org_session_selections USING btree (rp_session_id);


--
-- Name: idx_rp_base_org_sessions_live_binding; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_sessions_live_binding ON public.rp_sessions USING btree (op_session_binding_id) WHERE (revoked_at IS NULL);


--
-- Name: idx_rp_base_org_sessions_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_org_sessions_public_id ON public.rp_sessions USING btree (public_id);


--
-- Name: idx_rp_consumed_id_token_jtis_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_consumed_id_token_jtis_digest ON public.rp_consumed_id_token_jtis USING btree (jti_digest);


--
-- Name: idx_rp_consumed_id_token_jtis_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rp_consumed_id_token_jtis_expires_at ON public.rp_consumed_id_token_jtis USING btree (expires_at);


--
-- Name: idx_rp_login_attempts_expiry; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rp_login_attempts_expiry ON public.rp_login_attempts USING btree (expires_at);


--
-- Name: idx_rp_login_attempts_one_live_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_login_attempts_one_live_slot ON public.rp_login_attempts USING btree (handle_digest, client_id) WHERE ((status)::text = ANY ((ARRAY['pending'::character varying, 'exchanging'::character varying])::text[]));


--
-- Name: idx_rp_login_attempts_state_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_login_attempts_state_digest ON public.rp_login_attempts USING btree (state_digest);


--
-- Name: idx_rp_session_authentication_evidences_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_session_authentication_evidences_session ON public.rp_session_authentication_evidences USING btree (rp_session_id);


--
-- Name: idx_rp_step_up_audit_attempts_delivered; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_audit_attempts_delivered ON public.rp_step_up_audit_outbox_attempts USING btree (outbox_id) WHERE ((outcome)::text = 'delivered'::text);


--
-- Name: idx_rp_step_up_audit_attempts_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_audit_attempts_number ON public.rp_step_up_audit_outbox_attempts USING btree (outbox_id, attempt_number);


--
-- Name: idx_rp_step_up_audit_outboxes_delivery; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rp_step_up_audit_outboxes_delivery ON public.rp_step_up_audit_outboxes USING btree (delivery_state_id);


--
-- Name: idx_rp_step_up_audit_outboxes_event_uuid; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_audit_outboxes_event_uuid ON public.rp_step_up_audit_outboxes USING btree (event_uuid);


--
-- Name: idx_rp_step_up_audit_outboxes_rejected; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_audit_outboxes_rejected ON public.rp_step_up_audit_outboxes USING btree (realm, client_id, context_ref, reason_code) WHERE ((event_type)::text = 'step_up.attempt_rejected'::text);


--
-- Name: idx_rp_step_up_state_transitions_owner_to; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_state_transitions_owner_to ON public.rp_step_up_state_transitions USING btree (owner_id, to_state_id);


--
-- Name: idx_rp_step_up_states_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rp_step_up_states_expires_at ON public.rp_step_up_states USING btree (expires_at);


--
-- Name: idx_rp_step_up_states_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_states_public_id ON public.rp_step_up_states USING btree (public_id);


--
-- Name: idx_rp_step_up_states_state_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_step_up_states_state_digest ON public.rp_step_up_states USING btree (state_digest);


--
-- Name: index_base_sign_in_completion_receipts_on_completion_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completion_receipts_on_completion_id ON public.base_sign_in_completion_receipts USING btree (completion_id);


--
-- Name: index_base_sign_in_completion_receipts_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completion_receipts_on_rp_session_id ON public.base_sign_in_completion_receipts USING btree (rp_session_id);


--
-- Name: index_base_sign_in_completions_on_browser_reference_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completions_on_browser_reference_digest ON public.base_sign_in_completions USING btree (browser_reference_digest);


--
-- Name: index_base_sign_in_completions_on_login_attempt_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completions_on_login_attempt_id ON public.base_sign_in_completions USING btree (login_attempt_id);


--
-- Name: index_base_sign_in_completions_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completions_on_public_id ON public.base_sign_in_completions USING btree (public_id);


--
-- Name: index_base_sign_in_completions_on_reservation_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_completions_on_reservation_public_id ON public.base_sign_in_completions USING btree (reservation_public_id);


--
-- Name: index_base_sign_in_completions_on_state_and_deadline_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_base_sign_in_completions_on_state_and_deadline_at ON public.base_sign_in_completions USING btree (state, deadline_at);


--
-- Name: index_base_sign_in_staging_on_completion_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_base_sign_in_staging_on_completion_id ON public.base_sign_in_staging USING btree (completion_id);


--
-- Name: index_rp_event_receipts_on_op_session_binding_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_event_receipts_on_op_session_binding_id ON public.rp_event_receipts USING btree (op_session_binding_id);


--
-- Name: index_rp_identity_bindings_on_principal_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_identity_bindings_on_principal_id ON public.rp_identity_bindings USING btree (principal_id);


--
-- Name: index_rp_op_session_bindings_on_identity_binding_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_op_session_bindings_on_identity_binding_id ON public.rp_op_session_bindings USING btree (identity_binding_id);


--
-- Name: index_rp_session_refresh_tokens_on_refresh_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_session_refresh_tokens_on_refresh_expires_at ON public.rp_session_refresh_tokens USING btree (refresh_expires_at);


--
-- Name: index_rp_session_refresh_tokens_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_session_refresh_tokens_on_rp_session_id ON public.rp_session_refresh_tokens USING btree (rp_session_id);


--
-- Name: index_rp_session_step_up_evidences_on_id_token_jti_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_session_step_up_evidences_on_id_token_jti_digest ON public.rp_session_step_up_evidences USING btree (id_token_jti_digest);


--
-- Name: index_rp_session_step_up_evidences_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_session_step_up_evidences_on_rp_session_id ON public.rp_session_step_up_evidences USING btree (rp_session_id);


--
-- Name: index_rp_session_step_up_evidences_on_rp_step_up_state_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_session_step_up_evidences_on_rp_step_up_state_id ON public.rp_session_step_up_evidences USING btree (rp_step_up_state_id);


--
-- Name: index_rp_step_up_state_transitions_on_from_state_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_step_up_state_transitions_on_from_state_id ON public.rp_step_up_state_transitions USING btree (from_state_id);


--
-- Name: index_rp_step_up_state_transitions_on_to_state_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_step_up_state_transitions_on_to_state_id ON public.rp_step_up_state_transitions USING btree (to_state_id);


--
-- Name: index_rp_step_up_states_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_step_up_states_on_rp_session_id ON public.rp_step_up_states USING btree (rp_session_id);


--
-- Name: index_rp_step_up_states_on_state_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_step_up_states_on_state_id ON public.rp_step_up_states USING btree (state_id);


--
-- Name: base_sign_in_completion_receipts fk_rails_1b23810ffc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completion_receipts
    ADD CONSTRAINT fk_rails_1b23810ffc FOREIGN KEY (completion_id) REFERENCES public.base_sign_in_completions(id);


--
-- Name: rp_session_step_up_evidences fk_rails_2f4a39f660; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_step_up_evidences
    ADD CONSTRAINT fk_rails_2f4a39f660 FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- Name: rp_step_up_states fk_rails_35e30829e0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_states
    ADD CONSTRAINT fk_rails_35e30829e0 FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id);


--
-- Name: base_sign_in_staging fk_rails_412453509b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_staging
    ADD CONSTRAINT fk_rails_412453509b FOREIGN KEY (completion_id) REFERENCES public.base_sign_in_completions(id);


--
-- Name: rp_step_up_state_transitions fk_rails_42bc1ac3a0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_transitions
    ADD CONSTRAINT fk_rails_42bc1ac3a0 FOREIGN KEY (owner_id) REFERENCES public.rp_step_up_states(id) ON DELETE RESTRICT;


--
-- Name: rp_step_up_audit_outboxes fk_rails_544d18ae9b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outboxes
    ADD CONSTRAINT fk_rails_544d18ae9b FOREIGN KEY (delivery_state_id) REFERENCES public.rp_step_up_audit_outbox_delivery_states(id);


--
-- Name: base_sign_in_completions fk_rails_766f8ece7d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completions
    ADD CONSTRAINT fk_rails_766f8ece7d FOREIGN KEY (login_attempt_id) REFERENCES public.rp_login_attempts(id);


--
-- Name: rp_step_up_state_transitions fk_rails_80016e61ee; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_transitions
    ADD CONSTRAINT fk_rails_80016e61ee FOREIGN KEY (from_state_id) REFERENCES public.rp_step_up_state_statuses(id);


--
-- Name: rp_step_up_states fk_rails_8cf2fe3468; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_states
    ADD CONSTRAINT fk_rails_8cf2fe3468 FOREIGN KEY (state_id) REFERENCES public.rp_step_up_state_statuses(id);


--
-- Name: rp_step_up_audit_outbox_attempts fk_rails_9735bc9c9b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts
    ADD CONSTRAINT fk_rails_9735bc9c9b FOREIGN KEY (outbox_id) REFERENCES public.rp_step_up_audit_outboxes(id) ON DELETE RESTRICT;


--
-- Name: rp_session_refresh_tokens fk_rails_a85e524d5b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_refresh_tokens
    ADD CONSTRAINT fk_rails_a85e524d5b FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- Name: rp_step_up_state_transitions fk_rails_bcea73ea8c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_step_up_state_transitions
    ADD CONSTRAINT fk_rails_bcea73ea8c FOREIGN KEY (to_state_id) REFERENCES public.rp_step_up_state_statuses(id);


--
-- Name: base_sign_in_completion_receipts fk_rails_eccff72a87; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.base_sign_in_completion_receipts
    ADD CONSTRAINT fk_rails_eccff72a87 FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id);


--
-- Name: rp_session_step_up_evidences fk_rails_f5555dc3e5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_step_up_evidences
    ADD CONSTRAINT fk_rails_f5555dc3e5 FOREIGN KEY (rp_step_up_state_id) REFERENCES public.rp_step_up_states(id) ON DELETE CASCADE;


--
-- Name: rp_base_org_session_avatar_selections fk_rp_base_org_avatar_selection_parent; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_avatar_selections
    ADD CONSTRAINT fk_rp_base_org_avatar_selection_parent FOREIGN KEY (rp_session_id) REFERENCES public.rp_base_org_session_selections(rp_session_id) ON DELETE CASCADE;


--
-- Name: rp_event_receipts fk_rp_base_org_event_receipts_op_binding; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_event_receipts
    ADD CONSTRAINT fk_rp_base_org_event_receipts_op_binding FOREIGN KEY (op_session_binding_id) REFERENCES public.rp_op_session_bindings(id);


--
-- Name: rp_identity_bindings fk_rp_base_org_identity_bindings_principal; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_identity_bindings
    ADD CONSTRAINT fk_rp_base_org_identity_bindings_principal FOREIGN KEY (principal_id) REFERENCES public.rp_principals(id);


--
-- Name: rp_op_session_bindings fk_rp_base_org_op_session_bindings_identity; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_op_session_bindings
    ADD CONSTRAINT fk_rp_base_org_op_session_bindings_identity FOREIGN KEY (identity_binding_id) REFERENCES public.rp_identity_bindings(id);


--
-- Name: rp_base_org_session_selections fk_rp_base_org_selection_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_org_session_selections
    ADD CONSTRAINT fk_rp_base_org_selection_session FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- Name: rp_sessions fk_rp_base_org_sessions_op_binding; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_sessions
    ADD CONSTRAINT fk_rp_base_org_sessions_op_binding FOREIGN KEY (op_session_binding_id) REFERENCES public.rp_op_session_bindings(id);


--
-- Name: rp_session_authentication_evidences fk_rp_session_authentication_evidence_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_authentication_evidences
    ADD CONSTRAINT fk_rp_session_authentication_evidence_session FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261201063001'),
('20261130124100'),
('20261120222151'),
('20261120160201'),
('20261120160200'),
('20261120160100'),
('20261119120100'),
('20261119120000'),
('20261114140000'),
('20261114133631'),
('20261114133206'),
('20261112120054'),
('20261106143215'),
('20261106143211'),
('20261106143207'),
('20261106143203'),
('20261106143159'),
('20261106143155'),
('20261106064619'),
('20261106064615'),
('20261106064611'),
('20261106064607'),
('20261106064603'),
('20261106064341'),
('20261106005748'),
('20261106005646'),
('20261103183213'),
('20261103183212'),
('20261103112949'),
('20261103112945'),
('20261025100000'),
('20261023130001'),
('20261023130000'),
('20261020130001'),
('20261020130000'),
('20261019111033'),
('20261016220057'),
('20261016220037');

