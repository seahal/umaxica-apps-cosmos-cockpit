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
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN key SET (pg_attver=74617848);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN value SET (pg_attver=74617848);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN created_at SET (pg_attver=74617848);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN updated_at SET (pg_attver=74617848);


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
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN id SET (pg_attver=38929393280);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN completion_id SET (pg_attver=38929393280);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN rp_session_id SET (pg_attver=38929393280);
ALTER TABLE ONLY public.base_sign_in_completion_receipts ALTER COLUMN committed_at SET (pg_attver=38929393280);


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
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN id SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN public_id SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN login_attempt_id SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN reservation_public_id SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN subject_ref SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN browser_reference_digest SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN state SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN deadline_at SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN revision SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN created_at SET (pg_attver=38929308112);
ALTER TABLE ONLY public.base_sign_in_completions ALTER COLUMN updated_at SET (pg_attver=38929308112);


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
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN id SET (pg_attver=38929359072);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN completion_id SET (pg_attver=38929359072);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN review_values SET (pg_attver=38929359072);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN selection SET (pg_attver=38929359072);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN created_at SET (pg_attver=38929359072);
ALTER TABLE ONLY public.base_sign_in_staging ALTER COLUMN updated_at SET (pg_attver=38929359072);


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
-- Name: rp_base_app_session_selections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_base_app_session_selections (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    persona_public_id character varying(21) CONSTRAINT rp_base_app_session_selections_account_public_id_not_null NOT NULL,
    organization_public_id character varying(21) NOT NULL,
    organization_unit_public_id character varying(21) CONSTRAINT rp_base_app_session_selecti_organization_unit_public_i_not_null NOT NULL,
    avatar_public_id character varying(21) NOT NULL,
    selected_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_base_app_selection_public_ids CHECK (((char_length((persona_public_id)::text) = 21) AND (char_length((organization_public_id)::text) = 21) AND (char_length((organization_unit_public_id)::text) = 21) AND (char_length((avatar_public_id)::text) = 21)))
);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN rp_session_id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN persona_public_id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN organization_public_id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN organization_unit_public_id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN avatar_public_id SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN selected_at SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN created_at SET (pg_attver=74634280);
ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN updated_at SET (pg_attver=74634280);


--
-- Name: rp_base_app_session_selections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_base_app_session_selections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_base_app_session_selections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_base_app_session_selections_id_seq OWNED BY public.rp_base_app_session_selections.id;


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
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN id SET (pg_attver=74658056);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN jti_digest SET (pg_attver=74658056);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN expires_at SET (pg_attver=74658056);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN created_at SET (pg_attver=74658056);
ALTER TABLE ONLY public.rp_consumed_id_token_jtis ALTER COLUMN updated_at SET (pg_attver=74658056);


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
    CONSTRAINT chk_rp_base_app_event_receipts_cell CHECK ((((realm)::text = 'app'::text) AND ((client_id)::text = 'base-app-ww'::text)))
);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN id SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN op_session_binding_id SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN issuer SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN realm SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN client_id SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN event_type SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN jti_digest SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN expires_at SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN committed_at SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN created_at SET (pg_attver=74676704);
ALTER TABLE ONLY public.rp_event_receipts ALTER COLUMN updated_at SET (pg_attver=74676704);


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
    CONSTRAINT chk_rp_base_app_identity_bindings_cell CHECK ((((realm)::text = 'app'::text) AND ((client_id)::text = 'base-app-ww'::text)))
);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN id SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN principal_id SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN issuer SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN realm SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN client_id SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN subject SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN created_at SET (pg_attver=74711488);
ALTER TABLE ONLY public.rp_identity_bindings ALTER COLUMN updated_at SET (pg_attver=74711488);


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
-- Name: rp_login_attempt_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_login_attempt_sessions (
    rp_login_attempt_id uuid NOT NULL,
    rp_session_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.rp_login_attempt_sessions ALTER COLUMN rp_login_attempt_id SET (pg_attver=1942035408);
ALTER TABLE ONLY public.rp_login_attempt_sessions ALTER COLUMN rp_session_id SET (pg_attver=1942035408);
ALTER TABLE ONLY public.rp_login_attempt_sessions ALTER COLUMN created_at SET (pg_attver=1942035408);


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
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN id SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN handle_digest SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN state_digest SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN client_id SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN issuer SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN nonce SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN verifier SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN sender_key_version SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN dpop_jkt SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN return_path SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN status SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN expires_at SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN created_at SET (pg_attver=1941900120);
ALTER TABLE ONLY public.rp_login_attempts ALTER COLUMN updated_at SET (pg_attver=1941900120);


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
    CONSTRAINT chk_rp_base_app_op_session_bindings_cell CHECK ((((realm)::text = 'app'::text) AND ((client_id)::text = 'base-app-ww'::text)))
);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN id SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN identity_binding_id SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN issuer SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN realm SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN client_id SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN sid SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN revoked_at SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN created_at SET (pg_attver=74739784);
ALTER TABLE ONLY public.rp_op_session_bindings ALTER COLUMN updated_at SET (pg_attver=74739784);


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
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN issuer SET (pg_attver=3024644280);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN realm SET (pg_attver=3024644280);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN client_id SET (pg_attver=3024644280);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN sid SET (pg_attver=3024644280);
ALTER TABLE ONLY public.rp_op_session_tombstones ALTER COLUMN revoked_at SET (pg_attver=3024644280);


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
ALTER TABLE ONLY public.rp_principals ALTER COLUMN id SET (pg_attver=74768696);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN public_id SET (pg_attver=74768696);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN disabled_at SET (pg_attver=74768696);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN created_at SET (pg_attver=74768696);
ALTER TABLE ONLY public.rp_principals ALTER COLUMN updated_at SET (pg_attver=74768696);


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
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN id SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN rp_session_id SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN acr SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN amr SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN auth_time SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN id_token_jti_digest SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN authentication_context SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN created_at SET (pg_attver=74789064);
ALTER TABLE ONLY public.rp_session_authentication_evidences ALTER COLUMN updated_at SET (pg_attver=74789064);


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
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN id SET (pg_attver=6724696496);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN rp_session_id SET (pg_attver=6724696496);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN refresh_token SET (pg_attver=6724696496);
ALTER TABLE ONLY public.rp_session_refresh_tokens ALTER COLUMN refresh_expires_at SET (pg_attver=6724696496);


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
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN id SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN rp_session_id SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN rp_step_up_state_id SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN acr SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN amr SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN auth_time SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN id_token_jti_digest SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN created_at SET (pg_attver=12158368832);
ALTER TABLE ONLY public.rp_session_step_up_evidences ALTER COLUMN updated_at SET (pg_attver=12158368832);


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
    CONSTRAINT chk_rp_base_app_sessions_shape CHECK ((installed_generation >= 0)),
    CONSTRAINT chk_rp_sessions_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN id SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN public_id SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN op_session_binding_id SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN absolute_expires_at SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN revoked_at SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN installed_generation SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN current_access_jti_digest SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN current_access_expires_at SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN created_at SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN updated_at SET (pg_attver=74829144);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN logout_id_token_hint SET (pg_attver=6568478544);
ALTER TABLE ONLY public.rp_sessions ALTER COLUMN visa_status_valid_until SET (pg_attver=6568529680);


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
-- Name: rp_social_link_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE UNLOGGED TABLE public.rp_social_link_attempts (
    id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    rp_session_id bigint NOT NULL,
    provider character varying NOT NULL,
    state character varying NOT NULL,
    version integer DEFAULT 0 NOT NULL,
    browser_binding_digest bytea NOT NULL,
    attempt_ref_digest bytea NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_social_link_attempt_digests CHECK (((octet_length(browser_binding_digest) = 32) AND (octet_length(attempt_ref_digest) = 32))),
    CONSTRAINT chk_social_link_attempt_provider CHECK (((provider)::text = ANY ((ARRAY['google'::character varying, 'apple'::character varying])::text[]))),
    CONSTRAINT chk_social_link_attempt_state CHECK (((state)::text = ANY ((ARRAY['issued'::character varying, 'admitted'::character varying, 'candidate_received'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying, 'refused'::character varying])::text[]))),
    CONSTRAINT chk_social_link_attempt_version CHECK ((version >= 0))
);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN id SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN public_id SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN rp_session_id SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN provider SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN state SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN version SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN browser_binding_digest SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN attempt_ref_digest SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN expires_at SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN created_at SET (pg_attver=250127080);
ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN updated_at SET (pg_attver=250127080);


--
-- Name: rp_social_link_attempts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE UNLOGGED SEQUENCE public.rp_social_link_attempts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_social_link_attempts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_social_link_attempts_id_seq OWNED BY public.rp_social_link_attempts.id;


--
-- Name: rp_social_link_candidates; Type: TABLE; Schema: public; Owner: -
--

CREATE UNLOGGED TABLE public.rp_social_link_candidates (
    id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    issuer character varying NOT NULL,
    subject text NOT NULL,
    audience character varying NOT NULL,
    candidate_digest bytea NOT NULL,
    result_ref_digest bytea NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT chk_social_link_candidate_digests CHECK (((octet_length(candidate_digest) = 32) AND (octet_length(result_ref_digest) = 32)))
);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN id SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN attempt_id SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN issuer SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN subject SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN audience SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN candidate_digest SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN result_ref_digest SET (pg_attver=250296520);
ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN created_at SET (pg_attver=250296520);


--
-- Name: rp_social_link_candidates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE UNLOGGED SEQUENCE public.rp_social_link_candidates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_social_link_candidates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_social_link_candidates_id_seq OWNED BY public.rp_social_link_candidates.id;


--
-- Name: rp_social_link_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE UNLOGGED TABLE public.rp_social_link_transitions (
    id bigint NOT NULL,
    attempt_id bigint NOT NULL,
    version integer NOT NULL,
    from_state character varying NOT NULL,
    to_state character varying NOT NULL,
    reason character varying NOT NULL,
    occurred_at timestamp with time zone NOT NULL,
    CONSTRAINT chk_social_link_transition_states CHECK ((((from_state)::text = ANY ((ARRAY['issued'::character varying, 'admitted'::character varying, 'candidate_received'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying, 'refused'::character varying])::text[])) AND ((to_state)::text = ANY ((ARRAY['issued'::character varying, 'admitted'::character varying, 'candidate_received'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying, 'refused'::character varying])::text[])) AND ((from_state)::text <> (to_state)::text))),
    CONSTRAINT chk_social_link_transition_version CHECK ((version > 0))
);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN id SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN attempt_id SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN version SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN from_state SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN to_state SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN reason SET (pg_attver=250344080);
ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN occurred_at SET (pg_attver=250344080);


--
-- Name: rp_social_link_transitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE UNLOGGED SEQUENCE public.rp_social_link_transitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_social_link_transitions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_social_link_transitions_id_seq OWNED BY public.rp_social_link_transitions.id;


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
    CONSTRAINT chk_rp_step_up_attempt_failure_codes CHECK (((failure_code)::text = ANY (ARRAY[('none'::character varying)::text, ('chronicle_unavailable'::character varying)::text, ('retention_policy_missing'::character varying)::text, ('event_identity_conflict'::character varying)::text, ('chronicle_record_invalid'::character varying)::text, ('delivery_failed'::character varying)::text]))),
    CONSTRAINT chk_rp_step_up_audit_attempt_failure CHECK ((length((failure_code)::text) > 0)),
    CONSTRAINT chk_rp_step_up_audit_attempt_number CHECK ((attempt_number > 0)),
    CONSTRAINT chk_rp_step_up_audit_attempt_outcome CHECK (((outcome)::text = ANY (ARRAY[('delivered'::character varying)::text, ('failed'::character varying)::text]))),
    CONSTRAINT chk_rp_step_up_delivered_failure_none CHECK ((((outcome)::text <> 'delivered'::text) OR ((failure_code)::text = 'none'::text)))
);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN id SET (pg_attver=74852888);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN outbox_id SET (pg_attver=74852888);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN attempt_number SET (pg_attver=74852888);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN attempted_at SET (pg_attver=74852888);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN outcome SET (pg_attver=74852888);
ALTER TABLE ONLY public.rp_step_up_audit_outbox_attempts ALTER COLUMN failure_code SET (pg_attver=74852888);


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
ALTER TABLE ONLY public.rp_step_up_audit_outbox_delivery_states ALTER COLUMN id SET (pg_attver=74883592);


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
    CONSTRAINT chk_rp_step_up_audit_event CHECK (((event_type)::text = ANY (ARRAY[('step_up.requested'::character varying)::text, ('step_up.committed'::character varying)::text, ('step_up.installed'::character varying)::text, ('step_up.cancelled'::character varying)::text, ('step_up.expired'::character varying)::text, ('step_up.failed'::character varying)::text, ('step_up.refused'::character varying)::text, ('step_up.indeterminate'::character varying)::text, ('step_up.attempt_rejected'::character varying)::text]))),
    CONSTRAINT chk_rp_step_up_audit_payload CHECK (((jsonb_typeof(payload) = 'object'::text) AND ((((event_type)::text = 'step_up.requested'::text) AND (payload ?& ARRAY['rp_state_ref'::text, 'return_target_kind'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'return_target_kind'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.committed'::text) AND (payload ?& ARRAY['op_context_ref'::text, 'grant_ref'::text, 'verified_method'::text, 'auth_time'::text]) AND ((payload - ARRAY['op_context_ref'::text, 'grant_ref'::text, 'verified_method'::text, 'auth_time'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.installed'::text) AND (payload ?& ARRAY['rp_state_ref'::text, 'grant_ref'::text, 'installed_generation'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'grant_ref'::text, 'installed_generation'::text]) = '{}'::jsonb)) OR (((event_type)::text = ANY (ARRAY[('step_up.cancelled'::character varying)::text, ('step_up.expired'::character varying)::text])) AND ((payload ? 'op_context_ref'::text) <> (payload ? 'rp_state_ref'::text)) AND ((payload - ARRAY['op_context_ref'::text, 'rp_state_ref'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.failed'::text) AND (payload ?& ARRAY['op_context_ref'::text, 'failure_code'::text]) AND ((payload - ARRAY['op_context_ref'::text, 'failure_code'::text]) = '{}'::jsonb)) OR (((event_type)::text = ANY (ARRAY[('step_up.refused'::character varying)::text, ('step_up.indeterminate'::character varying)::text])) AND (payload ?& ARRAY['rp_state_ref'::text, 'failure_code'::text]) AND ((payload - ARRAY['rp_state_ref'::text, 'failure_code'::text]) = '{}'::jsonb)) OR (((event_type)::text = 'step_up.attempt_rejected'::text) AND (payload ?& ARRAY['context_ref'::text, 'rejection_code'::text]) AND ((payload - ARRAY['context_ref'::text, 'rejection_code'::text]) = '{}'::jsonb))))),
    CONSTRAINT chk_rp_step_up_audit_payload_codes CHECK (((((event_type)::text <> 'step_up.failed'::text) OR (COALESCE((payload ->> 'failure_code'::text), ''::text) = ANY (ARRAY['binding_mismatch'::text, 'expectation_mismatch'::text, 'policy_refused'::text, 'unsatisfiable_class'::text]))) AND (((event_type)::text <> ALL (ARRAY[('step_up.refused'::character varying)::text, ('step_up.indeterminate'::character varying)::text])) OR (COALESCE((payload ->> 'failure_code'::text), ''::text) = ANY (ARRAY['op_error'::text, 'generation_superseded'::text, 'session_invalid'::text, 'exchange_timeout'::text, 'dispatch_deadline_passed'::text]))) AND (((event_type)::text <> 'step_up.attempt_rejected'::text) OR (COALESCE((payload ->> 'rejection_code'::text), ''::text) = ANY (ARRAY['foreign_browser'::text, 'state_mismatch'::text, 'duplicate_callback'::text]))))),
    CONSTRAINT chk_rp_step_up_audit_realm CHECK (((realm)::text = 'APP'::text)),
    CONSTRAINT chk_rp_step_up_audit_reason CHECK ((length((reason_code)::text) > 0)),
    CONSTRAINT chk_rp_step_up_audit_reason_codes CHECK (((reason_code)::text = ANY (ARRAY[('requested'::character varying)::text, ('dispatch_started'::character varying)::text, ('completed'::character varying)::text, ('user_cancelled'::character varying)::text, ('expired'::character varying)::text, ('binding_mismatch'::character varying)::text, ('expectation_mismatch'::character varying)::text, ('policy_refused'::character varying)::text, ('unsatisfiable_class'::character varying)::text, ('op_error'::character varying)::text, ('generation_superseded'::character varying)::text, ('session_invalid'::character varying)::text, ('exchange_timeout'::character varying)::text, ('dispatch_deadline_passed'::character varying)::text, ('foreign_browser'::character varying)::text, ('state_mismatch'::character varying)::text, ('duplicate_callback'::character varying)::text])))
);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN id SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN event_uuid SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN event_type SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN realm SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN client_id SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN subject_ref SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN context_ref SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN reason_code SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN payload SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN occurred_at SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN delivery_state_id SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN created_at SET (pg_attver=74893240);
ALTER TABLE ONLY public.rp_step_up_audit_outboxes ALTER COLUMN updated_at SET (pg_attver=74893240);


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
ALTER TABLE ONLY public.rp_step_up_state_statuses ALTER COLUMN id SET (pg_attver=74939704);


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
    CONSTRAINT chk_rp_step_up_transition_reason CHECK (((reason_code)::text = ANY (ARRAY[('requested'::character varying)::text, ('dispatch_started'::character varying)::text, ('completed'::character varying)::text, ('user_cancelled'::character varying)::text, ('expired'::character varying)::text, ('binding_mismatch'::character varying)::text, ('expectation_mismatch'::character varying)::text, ('policy_refused'::character varying)::text, ('unsatisfiable_class'::character varying)::text, ('op_error'::character varying)::text, ('generation_superseded'::character varying)::text, ('session_invalid'::character varying)::text, ('exchange_timeout'::character varying)::text, ('dispatch_deadline_passed'::character varying)::text, ('foreign_browser'::character varying)::text, ('state_mismatch'::character varying)::text, ('duplicate_callback'::character varying)::text])))
);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN id SET (pg_attver=74949360);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN owner_id SET (pg_attver=74949360);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN from_state_id SET (pg_attver=74949360);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN to_state_id SET (pg_attver=74949360);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN reason_code SET (pg_attver=74949360);
ALTER TABLE ONLY public.rp_step_up_state_transitions ALTER COLUMN occurred_at SET (pg_attver=74949360);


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
    CONSTRAINT chk_rp_step_up_states_realm CHECK (((realm)::text = 'APP'::text))
);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN id SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN public_id SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN rp_session_id SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN state_digest SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN browser_binding_digest SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN nonce_digest SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN pkce_challenge SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN pkce_verifier_ciphertext SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN issuer SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN realm SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN client_id SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN return_target SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN initiating_generation SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN state_id SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN expires_at SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN created_at SET (pg_attver=74968008);
ALTER TABLE ONLY public.rp_step_up_states ALTER COLUMN updated_at SET (pg_attver=74968008);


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
ALTER TABLE ONLY public.schema_migrations ALTER COLUMN version SET (pg_attver=75015344);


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
-- Name: rp_base_app_session_selections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_app_session_selections ALTER COLUMN id SET DEFAULT nextval('public.rp_base_app_session_selections_id_seq'::regclass);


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
-- Name: rp_social_link_attempts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_attempts ALTER COLUMN id SET DEFAULT nextval('public.rp_social_link_attempts_id_seq'::regclass);


--
-- Name: rp_social_link_candidates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_candidates ALTER COLUMN id SET DEFAULT nextval('public.rp_social_link_candidates_id_seq'::regclass);


--
-- Name: rp_social_link_transitions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_transitions ALTER COLUMN id SET DEFAULT nextval('public.rp_social_link_transitions_id_seq'::regclass);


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
-- Name: rp_base_app_session_selections rp_base_app_session_selections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_app_session_selections
    ADD CONSTRAINT rp_base_app_session_selections_pkey PRIMARY KEY (id);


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
-- Name: rp_login_attempt_sessions rp_login_attempt_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_login_attempt_sessions
    ADD CONSTRAINT rp_login_attempt_sessions_pkey PRIMARY KEY (rp_login_attempt_id);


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
-- Name: rp_social_link_attempts rp_social_link_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_attempts
    ADD CONSTRAINT rp_social_link_attempts_pkey PRIMARY KEY (id);


--
-- Name: rp_social_link_candidates rp_social_link_candidates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_candidates
    ADD CONSTRAINT rp_social_link_candidates_pkey PRIMARY KEY (id);


--
-- Name: rp_social_link_transitions rp_social_link_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_transitions
    ADD CONSTRAINT rp_social_link_transitions_pkey PRIMARY KEY (id);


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
-- Name: idx_rp_base_app_event_receipts_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_event_receipts_identity ON public.rp_event_receipts USING btree (issuer, realm, client_id, event_type, jti_digest);


--
-- Name: idx_rp_base_app_identity_bindings_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_identity_bindings_identity ON public.rp_identity_bindings USING btree (issuer, realm, client_id, subject);


--
-- Name: idx_rp_base_app_op_session_bindings_identity; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_op_session_bindings_identity ON public.rp_op_session_bindings USING btree (issuer, realm, client_id, sid);


--
-- Name: idx_rp_base_app_principals_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_principals_public_id ON public.rp_principals USING btree (public_id);


--
-- Name: idx_rp_base_app_selection_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_selection_session ON public.rp_base_app_session_selections USING btree (rp_session_id);


--
-- Name: idx_rp_base_app_sessions_live_binding; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_sessions_live_binding ON public.rp_sessions USING btree (op_session_binding_id) WHERE (revoked_at IS NULL);


--
-- Name: idx_rp_base_app_sessions_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_base_app_sessions_public_id ON public.rp_sessions USING btree (public_id);


--
-- Name: idx_rp_consumed_id_token_jtis_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_consumed_id_token_jtis_digest ON public.rp_consumed_id_token_jtis USING btree (jti_digest);


--
-- Name: idx_rp_consumed_id_token_jtis_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_rp_consumed_id_token_jtis_expires_at ON public.rp_consumed_id_token_jtis USING btree (expires_at);


--
-- Name: idx_rp_login_attempt_sessions_session; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_rp_login_attempt_sessions_session ON public.rp_login_attempt_sessions USING btree (rp_session_id);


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
-- Name: index_rp_social_link_attempts_on_attempt_ref_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_social_link_attempts_on_attempt_ref_digest ON public.rp_social_link_attempts USING btree (attempt_ref_digest);


--
-- Name: index_rp_social_link_attempts_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_social_link_attempts_on_expires_at ON public.rp_social_link_attempts USING btree (expires_at);


--
-- Name: index_rp_social_link_attempts_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_social_link_attempts_on_public_id ON public.rp_social_link_attempts USING btree (public_id);


--
-- Name: index_rp_social_link_attempts_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_social_link_attempts_on_rp_session_id ON public.rp_social_link_attempts USING btree (rp_session_id);


--
-- Name: index_rp_social_link_candidates_on_attempt_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_social_link_candidates_on_attempt_id ON public.rp_social_link_candidates USING btree (attempt_id);


--
-- Name: index_rp_social_link_transitions_on_attempt_id_and_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_social_link_transitions_on_attempt_id_and_version ON public.rp_social_link_transitions USING btree (attempt_id, version);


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
-- Name: rp_social_link_transitions fk_rails_509f90da8e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_transitions
    ADD CONSTRAINT fk_rails_509f90da8e FOREIGN KEY (attempt_id) REFERENCES public.rp_social_link_attempts(id) ON DELETE CASCADE;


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
-- Name: rp_social_link_candidates fk_rails_d360e17537; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_candidates
    ADD CONSTRAINT fk_rails_d360e17537 FOREIGN KEY (attempt_id) REFERENCES public.rp_social_link_attempts(id) ON DELETE CASCADE;


--
-- Name: rp_social_link_attempts fk_rails_d6aee55a07; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_social_link_attempts
    ADD CONSTRAINT fk_rails_d6aee55a07 FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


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
-- Name: rp_event_receipts fk_rp_base_app_event_receipts_op_binding; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_event_receipts
    ADD CONSTRAINT fk_rp_base_app_event_receipts_op_binding FOREIGN KEY (op_session_binding_id) REFERENCES public.rp_op_session_bindings(id);


--
-- Name: rp_identity_bindings fk_rp_base_app_identity_bindings_principal; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_identity_bindings
    ADD CONSTRAINT fk_rp_base_app_identity_bindings_principal FOREIGN KEY (principal_id) REFERENCES public.rp_principals(id);


--
-- Name: rp_op_session_bindings fk_rp_base_app_op_session_bindings_identity; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_op_session_bindings
    ADD CONSTRAINT fk_rp_base_app_op_session_bindings_identity FOREIGN KEY (identity_binding_id) REFERENCES public.rp_identity_bindings(id);


--
-- Name: rp_base_app_session_selections fk_rp_base_app_selection_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_base_app_session_selections
    ADD CONSTRAINT fk_rp_base_app_selection_session FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- Name: rp_sessions fk_rp_base_app_sessions_op_binding; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_sessions
    ADD CONSTRAINT fk_rp_base_app_sessions_op_binding FOREIGN KEY (op_session_binding_id) REFERENCES public.rp_op_session_bindings(id);


--
-- Name: rp_login_attempt_sessions fk_rp_login_attempt_sessions_attempt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_login_attempt_sessions
    ADD CONSTRAINT fk_rp_login_attempt_sessions_attempt FOREIGN KEY (rp_login_attempt_id) REFERENCES public.rp_login_attempts(id);


--
-- Name: rp_login_attempt_sessions fk_rp_login_attempt_sessions_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_login_attempt_sessions
    ADD CONSTRAINT fk_rp_login_attempt_sessions_session FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id);


--
-- Name: rp_session_authentication_evidences fk_rp_session_authentication_evidence_session; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_session_authentication_evidences
    ADD CONSTRAINT fk_rp_session_authentication_evidence_session FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

--
-- Name: rp_passkey_enrollment_admissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_passkey_enrollment_admissions (
    id bigint NOT NULL,
    enrollment_id bigint NOT NULL,
    ceremony_digest character varying(64) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN id SET (pg_attver=53057754744);
ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN enrollment_id SET (pg_attver=53057754744);
ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN ceremony_digest SET (pg_attver=53057754744);
ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN created_at SET (pg_attver=53057754744);
ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN updated_at SET (pg_attver=53057754744);


--
-- Name: rp_passkey_enrollment_admissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_passkey_enrollment_admissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_passkey_enrollment_admissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_passkey_enrollment_admissions_id_seq OWNED BY public.rp_passkey_enrollment_admissions.id;


--
-- Name: rp_passkey_enrollment_candidates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_passkey_enrollment_candidates (
    id bigint NOT NULL,
    enrollment_id bigint NOT NULL,
    candidate_digest character varying(64) NOT NULL,
    result_digest character varying(64) NOT NULL,
    credential jsonb NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_rp_passkey_candidate_credential CHECK ((jsonb_typeof(credential) = 'object'::text))
);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN id SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN enrollment_id SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN candidate_digest SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN result_digest SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN credential SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN created_at SET (pg_attver=53057781808);
ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN updated_at SET (pg_attver=53057781808);


--
-- Name: rp_passkey_enrollment_candidates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_passkey_enrollment_candidates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_passkey_enrollment_candidates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_passkey_enrollment_candidates_id_seq OWNED BY public.rp_passkey_enrollment_candidates.id;


--
-- Name: rp_passkey_enrollment_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_passkey_enrollment_transitions (
    id bigint NOT NULL,
    enrollment_id bigint NOT NULL,
    from_status character varying NOT NULL,
    to_status character varying NOT NULL,
    reason character varying NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN id SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN enrollment_id SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN from_status SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN to_status SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN reason SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN created_at SET (pg_attver=53057827944);
ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN updated_at SET (pg_attver=53057827944);


--
-- Name: rp_passkey_enrollment_transitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_passkey_enrollment_transitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_passkey_enrollment_transitions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_passkey_enrollment_transitions_id_seq OWNED BY public.rp_passkey_enrollment_transitions.id;


--
-- Name: rp_passkey_enrollments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_passkey_enrollments (
    id bigint NOT NULL,
    rp_session_id bigint NOT NULL,
    public_id character varying(21) NOT NULL,
    client_ref character varying(21) NOT NULL,
    attempt_digest character varying(64) NOT NULL,
    browser_digest character varying(64) NOT NULL,
    status character varying NOT NULL,
    expires_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    bootstrap boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_rp_passkey_enrollment_status CHECK (((status)::text = ANY ((ARRAY['issued'::character varying, 'admitted'::character varying, 'candidate_received'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'expired'::character varying, 'refused'::character varying])::text[])))
);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN id SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN rp_session_id SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN public_id SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN client_ref SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN attempt_digest SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN browser_digest SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN status SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN expires_at SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN created_at SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN updated_at SET (pg_attver=53057712064);
ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN bootstrap SET (pg_attver=12959001192);


--
-- Name: rp_passkey_enrollments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_passkey_enrollments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_passkey_enrollments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_passkey_enrollments_id_seq OWNED BY public.rp_passkey_enrollments.id;


--
-- Name: rp_passkey_enrollment_admissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_admissions ALTER COLUMN id SET DEFAULT nextval('public.rp_passkey_enrollment_admissions_id_seq'::regclass);


--
-- Name: rp_passkey_enrollment_candidates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_candidates ALTER COLUMN id SET DEFAULT nextval('public.rp_passkey_enrollment_candidates_id_seq'::regclass);


--
-- Name: rp_passkey_enrollment_transitions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_transitions ALTER COLUMN id SET DEFAULT nextval('public.rp_passkey_enrollment_transitions_id_seq'::regclass);


--
-- Name: rp_passkey_enrollments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollments ALTER COLUMN id SET DEFAULT nextval('public.rp_passkey_enrollments_id_seq'::regclass);


--
-- Name: rp_passkey_enrollment_admissions rp_passkey_enrollment_admissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_admissions
    ADD CONSTRAINT rp_passkey_enrollment_admissions_pkey PRIMARY KEY (id);


--
-- Name: rp_passkey_enrollment_candidates rp_passkey_enrollment_candidates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_candidates
    ADD CONSTRAINT rp_passkey_enrollment_candidates_pkey PRIMARY KEY (id);


--
-- Name: rp_passkey_enrollment_transitions rp_passkey_enrollment_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_transitions
    ADD CONSTRAINT rp_passkey_enrollment_transitions_pkey PRIMARY KEY (id);


--
-- Name: rp_passkey_enrollments rp_passkey_enrollments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollments
    ADD CONSTRAINT rp_passkey_enrollments_pkey PRIMARY KEY (id);


--
-- Name: idx_on_client_ref_status_expires_at_fa58c5b040; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_client_ref_status_expires_at_fa58c5b040 ON public.rp_passkey_enrollments USING btree (client_ref, status, expires_at);


--
-- Name: index_rp_passkey_enrollment_admissions_on_enrollment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_passkey_enrollment_admissions_on_enrollment_id ON public.rp_passkey_enrollment_admissions USING btree (enrollment_id);


--
-- Name: index_rp_passkey_enrollment_candidates_on_enrollment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_passkey_enrollment_candidates_on_enrollment_id ON public.rp_passkey_enrollment_candidates USING btree (enrollment_id);


--
-- Name: index_rp_passkey_enrollment_candidates_on_result_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_passkey_enrollment_candidates_on_result_digest ON public.rp_passkey_enrollment_candidates USING btree (result_digest);


--
-- Name: index_rp_passkey_enrollment_transitions_on_enrollment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_passkey_enrollment_transitions_on_enrollment_id ON public.rp_passkey_enrollment_transitions USING btree (enrollment_id);


--
-- Name: index_rp_passkey_enrollments_on_attempt_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_passkey_enrollments_on_attempt_digest ON public.rp_passkey_enrollments USING btree (attempt_digest);


--
-- Name: index_rp_passkey_enrollments_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_passkey_enrollments_on_public_id ON public.rp_passkey_enrollments USING btree (public_id);


--
-- Name: index_rp_passkey_enrollments_on_rp_session_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_rp_passkey_enrollments_on_rp_session_id ON public.rp_passkey_enrollments USING btree (rp_session_id);


--
-- Name: rp_passkey_enrollment_transitions fk_rails_25f9479c08; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_transitions
    ADD CONSTRAINT fk_rails_25f9479c08 FOREIGN KEY (enrollment_id) REFERENCES public.rp_passkey_enrollments(id) ON DELETE CASCADE;


--
-- Name: rp_passkey_enrollments fk_rails_d41eef04ab; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollments
    ADD CONSTRAINT fk_rails_d41eef04ab FOREIGN KEY (rp_session_id) REFERENCES public.rp_sessions(id) ON DELETE CASCADE;


--
-- Name: rp_passkey_enrollment_candidates fk_rails_d63a36dfe2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_candidates
    ADD CONSTRAINT fk_rails_d63a36dfe2 FOREIGN KEY (enrollment_id) REFERENCES public.rp_passkey_enrollments(id) ON DELETE CASCADE;


--
-- Name: rp_passkey_enrollment_admissions fk_rails_efe91aaa4a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_passkey_enrollment_admissions
    ADD CONSTRAINT fk_rails_efe91aaa4a FOREIGN KEY (enrollment_id) REFERENCES public.rp_passkey_enrollments(id) ON DELETE CASCADE;


--
-- Name: rp_secret_step_up_intents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rp_secret_step_up_intents (
    id bigint NOT NULL,
    rp_step_up_state_id bigint NOT NULL,
    action character varying(12) NOT NULL,
    target_ref character varying(36) NOT NULL,
    CONSTRAINT chk_secret_step_up_intent_action CHECK (((action)::text = ANY ((ARRAY['reserve'::character varying, 'present'::character varying, 'confirm'::character varying, 'cancel'::character varying, 'reattempt'::character varying, 'rename'::character varying, 'revoke'::character varying])::text[]))),
    CONSTRAINT chk_secret_step_up_intent_target CHECK ((length((target_ref)::text) > 0))
);


--
-- Name: rp_secret_step_up_intents_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rp_secret_step_up_intents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rp_secret_step_up_intents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rp_secret_step_up_intents_id_seq OWNED BY public.rp_secret_step_up_intents.id;


--
-- Name: rp_secret_step_up_intents id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_secret_step_up_intents ALTER COLUMN id SET DEFAULT nextval('public.rp_secret_step_up_intents_id_seq'::regclass);


--
-- Name: rp_secret_step_up_intents rp_secret_step_up_intents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_secret_step_up_intents
    ADD CONSTRAINT rp_secret_step_up_intents_pkey PRIMARY KEY (id);


--
-- Name: index_rp_secret_step_up_intents_on_rp_step_up_state_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rp_secret_step_up_intents_on_rp_step_up_state_id ON public.rp_secret_step_up_intents USING btree (rp_step_up_state_id);


--
-- Name: rp_secret_step_up_intents fk_rails_36c3520f30; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rp_secret_step_up_intents
    ADD CONSTRAINT fk_rails_36c3520f30 FOREIGN KEY (rp_step_up_state_id) REFERENCES public.rp_step_up_states(id) ON DELETE CASCADE;

INSERT INTO "schema_migrations" (version) VALUES
('20261201063000'),
('20261201170000'),
('20261130124100'),
('20261129170000'),
('20261123160100'),
('20261123160101'),
('20261120222146'),
('20261120160201'),
('20261120160200'),
('20261120160100'),
('20261119120100'),
('20261118130002'),
('20261118130001'),
('20261118130000'),
('20261114140000'),
('20261114133628'),
('20261114133201'),
('20261112120027'),
('20261106005739'),
('20261106005640'),
('20261105065920'),
('20261105065916'),
('20261105065912'),
('20261105065512'),
('20261105065508'),
('20261105065207'),
('20261105064233'),
('20261105063737'),
('20261103183209'),
('20261103183208'),
('20261103112941'),
('20261103112937'),
('20261025100000'),
('20261023130001'),
('20261023130000'),
('20261020130001'),
('20261020130000'),
('20261019111006'),
('20261016220050'),
('20261016220030');

