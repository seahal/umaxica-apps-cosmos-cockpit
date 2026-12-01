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

--
-- Name: citext; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS citext WITH SCHEMA public;


--
-- Name: EXTENSION citext; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION citext IS 'data type for case-insensitive character strings';


--
-- Name: pgcrypto; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;


--
-- Name: EXTENSION pgcrypto; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgcrypto IS 'cryptographic functions';


--
-- Name: prevent_app_preference_public_id_mutation(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.prevent_app_preference_public_id_mutation() RETURNS trigger
    LANGUAGE plpgsql
    AS $$ BEGIN IF NEW.public_id IS DISTINCT FROM OLD.public_id THEN RAISE EXCEPTION 'preference public identity cannot be changed' USING ERRCODE = '23514', CONSTRAINT = 'app_preferences_public_id_immutable'; END IF; RETURN NEW; END; $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: app_browser_affinities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_browser_affinities (
    id bigint NOT NULL,
    host character varying(253) NOT NULL,
    reference_digest bytea NOT NULL,
    last_sign_in_method character varying NOT NULL,
    state character varying DEFAULT 'active'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT browser_record_state CHECK (((state)::text = ANY ((ARRAY['active'::character varying, 'invalidated'::character varying])::text[]))),
    CONSTRAINT browser_reference_digest_size CHECK ((octet_length(reference_digest) = 32))
);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN id SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN host SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN reference_digest SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN last_sign_in_method SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN state SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN expires_at SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN created_at SET (pg_attver=15013485296);
ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN updated_at SET (pg_attver=15013485296);


--
-- Name: app_browser_affinities_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_browser_affinities_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_browser_affinities_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_browser_affinities_id_seq OWNED BY public.app_browser_affinities.id;


--
-- Name: app_browser_consents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_browser_consents (
    id bigint NOT NULL,
    host character varying(253) NOT NULL,
    reference_digest bytea NOT NULL,
    consented boolean DEFAULT false NOT NULL,
    functional boolean DEFAULT false NOT NULL,
    performant boolean DEFAULT false NOT NULL,
    targetable boolean DEFAULT false NOT NULL,
    policy_version character varying NOT NULL,
    decided_at timestamp with time zone NOT NULL,
    state character varying DEFAULT 'active'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT browser_record_state CHECK (((state)::text = ANY ((ARRAY['active'::character varying, 'invalidated'::character varying])::text[]))),
    CONSTRAINT browser_reference_digest_size CHECK ((octet_length(reference_digest) = 32))
);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN id SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN host SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN reference_digest SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN consented SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN functional SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN performant SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN targetable SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN policy_version SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN decided_at SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN state SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN expires_at SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN created_at SET (pg_attver=15013439280);
ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN updated_at SET (pg_attver=15013439280);


--
-- Name: app_browser_consents_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_browser_consents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_browser_consents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_browser_consents_id_seq OWNED BY public.app_browser_consents.id;


--
-- Name: app_browser_experiences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_browser_experiences (
    id bigint NOT NULL,
    host character varying(253) NOT NULL,
    reference_digest bytea NOT NULL,
    explicit_values jsonb DEFAULT '{}'::jsonb NOT NULL,
    state character varying DEFAULT 'active'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT browser_explicit_values_object CHECK ((jsonb_typeof(explicit_values) = 'object'::text)),
    CONSTRAINT browser_record_state CHECK (((state)::text = ANY ((ARRAY['active'::character varying, 'invalidated'::character varying])::text[]))),
    CONSTRAINT browser_reference_digest_size CHECK ((octet_length(reference_digest) = 32))
);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN id SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN host SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN reference_digest SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN explicit_values SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN state SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN expires_at SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN created_at SET (pg_attver=15013397288);
ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN updated_at SET (pg_attver=15013397288);


--
-- Name: app_browser_experiences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_browser_experiences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_browser_experiences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_browser_experiences_id_seq OWNED BY public.app_browser_experiences.id;


--
-- Name: app_preference_adult_content_gate_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_adult_content_gate_options (
    id bigint CONSTRAINT app_preference_r18_display_stopper_options_id_not_null NOT NULL
);
ALTER TABLE ONLY public.app_preference_adult_content_gate_options ALTER COLUMN id SET (pg_attver=126528640);


--
-- Name: app_preference_adult_content_gate_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_adult_content_gate_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_adult_content_gate_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_adult_content_gate_options_id_seq OWNED BY public.app_preference_adult_content_gate_options.id;


--
-- Name: app_preference_adult_content_gates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_adult_content_gates (
    id bigint CONSTRAINT app_preference_r18_display_stoppers_id_not_null NOT NULL,
    preference_id bigint CONSTRAINT app_preference_r18_display_stoppers_preference_id_not_null NOT NULL,
    option_id bigint CONSTRAINT app_preference_r18_display_stoppers_option_id_not_null NOT NULL,
    created_at timestamp(6) with time zone CONSTRAINT app_preference_r18_display_stoppers_created_at_not_null NOT NULL,
    updated_at timestamp(6) with time zone CONSTRAINT app_preference_r18_display_stoppers_updated_at_not_null NOT NULL
);
ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN id SET (pg_attver=126541080);
ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN preference_id SET (pg_attver=126541080);
ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN option_id SET (pg_attver=126541080);
ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN created_at SET (pg_attver=126541080);
ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN updated_at SET (pg_attver=126541080);


--
-- Name: app_preference_adult_content_gates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_adult_content_gates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_adult_content_gates_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_adult_content_gates_id_seq OWNED BY public.app_preference_adult_content_gates.id;


--
-- Name: app_preference_browser_bindings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_browser_bindings (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    digest character varying(64) NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT app_preference_browser_bindings_digest_format CHECK (((digest)::text ~ '^[0-9a-f]{64}$'::text))
);
ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN id SET (pg_attver=126672728);
ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN preference_id SET (pg_attver=126672728);
ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN digest SET (pg_attver=126672728);
ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN created_at SET (pg_attver=126672728);
ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN updated_at SET (pg_attver=126672728);


--
-- Name: app_preference_browser_bindings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_browser_bindings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_browser_bindings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_browser_bindings_id_seq OWNED BY public.app_preference_browser_bindings.id;


--
-- Name: app_preference_consent_receipts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_consent_receipts (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    version uuid NOT NULL,
    recorded_at timestamp(6) with time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN id SET (pg_attver=126648760);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN preference_id SET (pg_attver=126648760);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN version SET (pg_attver=126648760);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN recorded_at SET (pg_attver=126648760);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN created_at SET (pg_attver=126648760);
ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN updated_at SET (pg_attver=126648760);


--
-- Name: app_preference_consent_receipts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_consent_receipts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_consent_receipts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_consent_receipts_id_seq OWNED BY public.app_preference_consent_receipts.id;


--
-- Name: app_preference_cookies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_cookies (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    consented boolean DEFAULT false NOT NULL,
    functional boolean DEFAULT false NOT NULL,
    performant boolean DEFAULT false NOT NULL,
    targetable boolean DEFAULT false NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN id SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN preference_id SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN consented SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN functional SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN performant SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN targetable SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN created_at SET (pg_attver=125876848);
ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN updated_at SET (pg_attver=125876848);


--
-- Name: app_preference_cookies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_cookies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_cookies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_cookies_id_seq OWNED BY public.app_preference_cookies.id;


--
-- Name: app_preference_currencies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_currencies (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN id SET (pg_attver=125906856);
ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN preference_id SET (pg_attver=125906856);
ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN option_id SET (pg_attver=125906856);
ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN created_at SET (pg_attver=125906856);
ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN updated_at SET (pg_attver=125906856);


--
-- Name: app_preference_currencies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_currencies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_currencies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_currencies_id_seq OWNED BY public.app_preference_currencies.id;


--
-- Name: app_preference_currency_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_currency_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_currency_options ALTER COLUMN id SET (pg_attver=125927416);


--
-- Name: app_preference_currency_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_currency_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_currency_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_currency_options_id_seq OWNED BY public.app_preference_currency_options.id;


--
-- Name: app_preference_date_format_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_date_format_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_date_format_options ALTER COLUMN id SET (pg_attver=125939824);


--
-- Name: app_preference_date_format_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_date_format_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_date_format_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_date_format_options_id_seq OWNED BY public.app_preference_date_format_options.id;


--
-- Name: app_preference_date_formats; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_date_formats (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN id SET (pg_attver=125955960);
ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN preference_id SET (pg_attver=125955960);
ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN option_id SET (pg_attver=125955960);
ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN created_at SET (pg_attver=125955960);
ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN updated_at SET (pg_attver=125955960);


--
-- Name: app_preference_date_formats_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_date_formats_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_date_formats_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_date_formats_id_seq OWNED BY public.app_preference_date_formats.id;


--
-- Name: app_preference_densities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_densities (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN id SET (pg_attver=125989736);
ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN preference_id SET (pg_attver=125989736);
ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN option_id SET (pg_attver=125989736);
ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN created_at SET (pg_attver=125989736);
ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN updated_at SET (pg_attver=125989736);


--
-- Name: app_preference_densities_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_densities_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_densities_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_densities_id_seq OWNED BY public.app_preference_densities.id;


--
-- Name: app_preference_density_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_density_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_density_options ALTER COLUMN id SET (pg_attver=126010600);


--
-- Name: app_preference_density_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_density_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_density_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_density_options_id_seq OWNED BY public.app_preference_density_options.id;


--
-- Name: app_preference_language_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_language_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_language_options ALTER COLUMN id SET (pg_attver=126061112);


--
-- Name: app_preference_language_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_language_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_language_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_language_options_id_seq OWNED BY public.app_preference_language_options.id;


--
-- Name: app_preference_languages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_languages (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN id SET (pg_attver=126073456);
ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN preference_id SET (pg_attver=126073456);
ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN option_id SET (pg_attver=126073456);
ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN created_at SET (pg_attver=126073456);
ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN updated_at SET (pg_attver=126073456);


--
-- Name: app_preference_languages_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_languages_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_languages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_languages_id_seq OWNED BY public.app_preference_languages.id;


--
-- Name: app_preference_motion_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_motion_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_motion_options ALTER COLUMN id SET (pg_attver=126093968);


--
-- Name: app_preference_motion_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_motion_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_motion_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_motion_options_id_seq OWNED BY public.app_preference_motion_options.id;


--
-- Name: app_preference_motions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_motions (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN id SET (pg_attver=126106336);
ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN preference_id SET (pg_attver=126106336);
ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN option_id SET (pg_attver=126106336);
ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN created_at SET (pg_attver=126106336);
ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN updated_at SET (pg_attver=126106336);


--
-- Name: app_preference_motions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_motions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_motions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_motions_id_seq OWNED BY public.app_preference_motions.id;


--
-- Name: app_preference_page_size_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_page_size_options (
    id bigint CONSTRAINT app_preference_items_per_page_options_id_not_null NOT NULL
);
ALTER TABLE ONLY public.app_preference_page_size_options ALTER COLUMN id SET (pg_attver=126024264);


--
-- Name: app_preference_page_size_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_page_size_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_page_size_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_page_size_options_id_seq OWNED BY public.app_preference_page_size_options.id;


--
-- Name: app_preference_page_sizes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_page_sizes (
    id bigint CONSTRAINT app_preference_items_per_pages_id_not_null NOT NULL,
    preference_id bigint CONSTRAINT app_preference_items_per_pages_preference_id_not_null NOT NULL,
    option_id bigint CONSTRAINT app_preference_items_per_pages_option_id_not_null NOT NULL,
    created_at timestamp(6) with time zone CONSTRAINT app_preference_items_per_pages_created_at_not_null NOT NULL,
    updated_at timestamp(6) with time zone CONSTRAINT app_preference_items_per_pages_updated_at_not_null NOT NULL
);
ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN id SET (pg_attver=126036688);
ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN preference_id SET (pg_attver=126036688);
ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN option_id SET (pg_attver=126036688);
ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN created_at SET (pg_attver=126036688);
ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN updated_at SET (pg_attver=126036688);


--
-- Name: app_preference_page_sizes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_page_sizes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_page_sizes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_page_sizes_id_seq OWNED BY public.app_preference_page_sizes.id;


--
-- Name: app_preference_region_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_region_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_region_options ALTER COLUMN id SET (pg_attver=126126960);


--
-- Name: app_preference_region_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_region_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_region_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_region_options_id_seq OWNED BY public.app_preference_region_options.id;


--
-- Name: app_preference_regions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_regions (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN id SET (pg_attver=126143272);
ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN preference_id SET (pg_attver=126143272);
ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN option_id SET (pg_attver=126143272);
ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN created_at SET (pg_attver=126143272);
ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN updated_at SET (pg_attver=126143272);


--
-- Name: app_preference_regions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_regions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_regions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_regions_id_seq OWNED BY public.app_preference_regions.id;


--
-- Name: app_preference_statuses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_statuses (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_statuses ALTER COLUMN id SET (pg_attver=126778112);


--
-- Name: app_preference_statuses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_statuses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_statuses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_statuses_id_seq OWNED BY public.app_preference_statuses.id;


--
-- Name: app_preference_theme_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_theme_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_theme_options ALTER COLUMN id SET (pg_attver=126176424);


--
-- Name: app_preference_theme_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_theme_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_theme_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_theme_options_id_seq OWNED BY public.app_preference_theme_options.id;


--
-- Name: app_preference_themes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_themes (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN id SET (pg_attver=126189136);
ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN preference_id SET (pg_attver=126189136);
ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN option_id SET (pg_attver=126189136);
ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN created_at SET (pg_attver=126189136);
ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN updated_at SET (pg_attver=126189136);


--
-- Name: app_preference_themes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_themes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_themes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_themes_id_seq OWNED BY public.app_preference_themes.id;


--
-- Name: app_preference_time_format_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_time_format_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_time_format_options ALTER COLUMN id SET (pg_attver=126210104);


--
-- Name: app_preference_time_format_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_time_format_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_time_format_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_time_format_options_id_seq OWNED BY public.app_preference_time_format_options.id;


--
-- Name: app_preference_time_formats; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_time_formats (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN id SET (pg_attver=126226448);
ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN preference_id SET (pg_attver=126226448);
ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN option_id SET (pg_attver=126226448);
ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN created_at SET (pg_attver=126226448);
ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN updated_at SET (pg_attver=126226448);


--
-- Name: app_preference_time_formats_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_time_formats_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_time_formats_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_time_formats_id_seq OWNED BY public.app_preference_time_formats.id;


--
-- Name: app_preference_timezone_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_timezone_options (
    id bigint NOT NULL
);
ALTER TABLE ONLY public.app_preference_timezone_options ALTER COLUMN id SET (pg_attver=126256008);


--
-- Name: app_preference_timezone_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_timezone_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_timezone_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_timezone_options_id_seq OWNED BY public.app_preference_timezone_options.id;


--
-- Name: app_preference_timezones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_timezones (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN id SET (pg_attver=126268360);
ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN preference_id SET (pg_attver=126268360);
ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN option_id SET (pg_attver=126268360);
ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN created_at SET (pg_attver=126268360);
ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN updated_at SET (pg_attver=126268360);


--
-- Name: app_preference_timezones_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_timezones_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_timezones_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_timezones_id_seq OWNED BY public.app_preference_timezones.id;


--
-- Name: app_preference_web_push_options; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_web_push_options (
    id bigint NOT NULL,
    CONSTRAINT app_preference_web_push_options_closed CHECK ((id = ANY (ARRAY[(0)::bigint, (1)::bigint])))
);
ALTER TABLE ONLY public.app_preference_web_push_options ALTER COLUMN id SET (pg_attver=126701544);


--
-- Name: app_preference_web_push_options_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_web_push_options_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_web_push_options_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_web_push_options_id_seq OWNED BY public.app_preference_web_push_options.id;


--
-- Name: app_preference_web_pushes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preference_web_pushes (
    id bigint NOT NULL,
    preference_id bigint NOT NULL,
    option_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN id SET (pg_attver=126716944);
ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN preference_id SET (pg_attver=126716944);
ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN option_id SET (pg_attver=126716944);
ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN created_at SET (pg_attver=126716944);
ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN updated_at SET (pg_attver=126716944);


--
-- Name: app_preference_web_pushes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preference_web_pushes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preference_web_pushes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preference_web_pushes_id_seq OWNED BY public.app_preference_web_pushes.id;


--
-- Name: app_preferences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_preferences (
    id bigint NOT NULL,
    jti character varying NOT NULL,
    public_id character varying(21) NOT NULL,
    status_id bigint DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    last_issued_at timestamp(6) with time zone NOT NULL,
    last_issued_expires_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_app_preferences_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN id SET (pg_attver=126289672);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN jti SET (pg_attver=126289672);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN public_id SET (pg_attver=126599744);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN status_id SET (pg_attver=126599744);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN created_at SET (pg_attver=126599744);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN updated_at SET (pg_attver=126599744);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN last_issued_at SET (pg_attver=126761656);
ALTER TABLE ONLY public.app_preferences ALTER COLUMN last_issued_expires_at SET (pg_attver=126762928);


--
-- Name: app_preferences_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.app_preferences_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: app_preferences_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.app_preferences_id_seq OWNED BY public.app_preferences.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN key SET (pg_attver=125614608);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN value SET (pg_attver=125614608);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN created_at SET (pg_attver=125614608);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN updated_at SET (pg_attver=125614608);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);
ALTER TABLE ONLY public.schema_migrations ALTER COLUMN version SET (pg_attver=125599896);


--
-- Name: app_browser_affinities id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_affinities ALTER COLUMN id SET DEFAULT nextval('public.app_browser_affinities_id_seq'::regclass);


--
-- Name: app_browser_consents id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_consents ALTER COLUMN id SET DEFAULT nextval('public.app_browser_consents_id_seq'::regclass);


--
-- Name: app_browser_experiences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_experiences ALTER COLUMN id SET DEFAULT nextval('public.app_browser_experiences_id_seq'::regclass);


--
-- Name: app_preference_adult_content_gate_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gate_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_adult_content_gate_options_id_seq'::regclass);


--
-- Name: app_preference_adult_content_gates id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gates ALTER COLUMN id SET DEFAULT nextval('public.app_preference_adult_content_gates_id_seq'::regclass);


--
-- Name: app_preference_browser_bindings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_browser_bindings ALTER COLUMN id SET DEFAULT nextval('public.app_preference_browser_bindings_id_seq'::regclass);


--
-- Name: app_preference_consent_receipts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_consent_receipts ALTER COLUMN id SET DEFAULT nextval('public.app_preference_consent_receipts_id_seq'::regclass);


--
-- Name: app_preference_cookies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_cookies ALTER COLUMN id SET DEFAULT nextval('public.app_preference_cookies_id_seq'::regclass);


--
-- Name: app_preference_currencies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currencies ALTER COLUMN id SET DEFAULT nextval('public.app_preference_currencies_id_seq'::regclass);


--
-- Name: app_preference_currency_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currency_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_currency_options_id_seq'::regclass);


--
-- Name: app_preference_date_format_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_format_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_date_format_options_id_seq'::regclass);


--
-- Name: app_preference_date_formats id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_formats ALTER COLUMN id SET DEFAULT nextval('public.app_preference_date_formats_id_seq'::regclass);


--
-- Name: app_preference_densities id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_densities ALTER COLUMN id SET DEFAULT nextval('public.app_preference_densities_id_seq'::regclass);


--
-- Name: app_preference_density_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_density_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_density_options_id_seq'::regclass);


--
-- Name: app_preference_language_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_language_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_language_options_id_seq'::regclass);


--
-- Name: app_preference_languages id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_languages ALTER COLUMN id SET DEFAULT nextval('public.app_preference_languages_id_seq'::regclass);


--
-- Name: app_preference_motion_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motion_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_motion_options_id_seq'::regclass);


--
-- Name: app_preference_motions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motions ALTER COLUMN id SET DEFAULT nextval('public.app_preference_motions_id_seq'::regclass);


--
-- Name: app_preference_page_size_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_size_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_page_size_options_id_seq'::regclass);


--
-- Name: app_preference_page_sizes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_sizes ALTER COLUMN id SET DEFAULT nextval('public.app_preference_page_sizes_id_seq'::regclass);


--
-- Name: app_preference_region_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_region_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_region_options_id_seq'::regclass);


--
-- Name: app_preference_regions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_regions ALTER COLUMN id SET DEFAULT nextval('public.app_preference_regions_id_seq'::regclass);


--
-- Name: app_preference_statuses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_statuses ALTER COLUMN id SET DEFAULT nextval('public.app_preference_statuses_id_seq'::regclass);


--
-- Name: app_preference_theme_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_theme_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_theme_options_id_seq'::regclass);


--
-- Name: app_preference_themes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_themes ALTER COLUMN id SET DEFAULT nextval('public.app_preference_themes_id_seq'::regclass);


--
-- Name: app_preference_time_format_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_format_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_time_format_options_id_seq'::regclass);


--
-- Name: app_preference_time_formats id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_formats ALTER COLUMN id SET DEFAULT nextval('public.app_preference_time_formats_id_seq'::regclass);


--
-- Name: app_preference_timezone_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezone_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_timezone_options_id_seq'::regclass);


--
-- Name: app_preference_timezones id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezones ALTER COLUMN id SET DEFAULT nextval('public.app_preference_timezones_id_seq'::regclass);


--
-- Name: app_preference_web_push_options id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_push_options ALTER COLUMN id SET DEFAULT nextval('public.app_preference_web_push_options_id_seq'::regclass);


--
-- Name: app_preference_web_pushes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_pushes ALTER COLUMN id SET DEFAULT nextval('public.app_preference_web_pushes_id_seq'::regclass);


--
-- Name: app_preferences id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preferences ALTER COLUMN id SET DEFAULT nextval('public.app_preferences_id_seq'::regclass);


--
-- Name: app_browser_affinities app_browser_affinities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_affinities
    ADD CONSTRAINT app_browser_affinities_pkey PRIMARY KEY (id);


--
-- Name: app_browser_consents app_browser_consents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_consents
    ADD CONSTRAINT app_browser_consents_pkey PRIMARY KEY (id);


--
-- Name: app_browser_experiences app_browser_experiences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_browser_experiences
    ADD CONSTRAINT app_browser_experiences_pkey PRIMARY KEY (id);


--
-- Name: app_preference_adult_content_gate_options app_preference_adult_content_gate_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gate_options
    ADD CONSTRAINT app_preference_adult_content_gate_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_adult_content_gates app_preference_adult_content_gates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gates
    ADD CONSTRAINT app_preference_adult_content_gates_pkey PRIMARY KEY (id);


--
-- Name: app_preference_browser_bindings app_preference_browser_bindings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_browser_bindings
    ADD CONSTRAINT app_preference_browser_bindings_pkey PRIMARY KEY (id);


--
-- Name: app_preference_consent_receipts app_preference_consent_receipts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_consent_receipts
    ADD CONSTRAINT app_preference_consent_receipts_pkey PRIMARY KEY (id);


--
-- Name: app_preference_cookies app_preference_cookies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_cookies
    ADD CONSTRAINT app_preference_cookies_pkey PRIMARY KEY (id);


--
-- Name: app_preference_currencies app_preference_currencies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currencies
    ADD CONSTRAINT app_preference_currencies_pkey PRIMARY KEY (id);


--
-- Name: app_preference_currency_options app_preference_currency_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currency_options
    ADD CONSTRAINT app_preference_currency_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_date_format_options app_preference_date_format_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_format_options
    ADD CONSTRAINT app_preference_date_format_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_date_formats app_preference_date_formats_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_formats
    ADD CONSTRAINT app_preference_date_formats_pkey PRIMARY KEY (id);


--
-- Name: app_preference_densities app_preference_densities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_densities
    ADD CONSTRAINT app_preference_densities_pkey PRIMARY KEY (id);


--
-- Name: app_preference_density_options app_preference_density_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_density_options
    ADD CONSTRAINT app_preference_density_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_language_options app_preference_language_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_language_options
    ADD CONSTRAINT app_preference_language_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_languages app_preference_languages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_languages
    ADD CONSTRAINT app_preference_languages_pkey PRIMARY KEY (id);


--
-- Name: app_preference_motion_options app_preference_motion_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motion_options
    ADD CONSTRAINT app_preference_motion_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_motions app_preference_motions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motions
    ADD CONSTRAINT app_preference_motions_pkey PRIMARY KEY (id);


--
-- Name: app_preference_page_size_options app_preference_page_size_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_size_options
    ADD CONSTRAINT app_preference_page_size_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_page_sizes app_preference_page_sizes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_sizes
    ADD CONSTRAINT app_preference_page_sizes_pkey PRIMARY KEY (id);


--
-- Name: app_preference_region_options app_preference_region_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_region_options
    ADD CONSTRAINT app_preference_region_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_regions app_preference_regions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_regions
    ADD CONSTRAINT app_preference_regions_pkey PRIMARY KEY (id);


--
-- Name: app_preference_statuses app_preference_statuses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_statuses
    ADD CONSTRAINT app_preference_statuses_pkey PRIMARY KEY (id);


--
-- Name: app_preference_theme_options app_preference_theme_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_theme_options
    ADD CONSTRAINT app_preference_theme_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_themes app_preference_themes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_themes
    ADD CONSTRAINT app_preference_themes_pkey PRIMARY KEY (id);


--
-- Name: app_preference_time_format_options app_preference_time_format_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_format_options
    ADD CONSTRAINT app_preference_time_format_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_time_formats app_preference_time_formats_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_formats
    ADD CONSTRAINT app_preference_time_formats_pkey PRIMARY KEY (id);


--
-- Name: app_preference_timezone_options app_preference_timezone_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezone_options
    ADD CONSTRAINT app_preference_timezone_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_timezones app_preference_timezones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezones
    ADD CONSTRAINT app_preference_timezones_pkey PRIMARY KEY (id);


--
-- Name: app_preference_web_push_options app_preference_web_push_options_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_push_options
    ADD CONSTRAINT app_preference_web_push_options_pkey PRIMARY KEY (id);


--
-- Name: app_preference_web_pushes app_preference_web_pushes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_pushes
    ADD CONSTRAINT app_preference_web_pushes_pkey PRIMARY KEY (id);


--
-- Name: app_preferences app_preferences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preferences
    ADD CONSTRAINT app_preferences_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: index_app_browser_affinities_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_browser_affinities_on_expires_at ON public.app_browser_affinities USING btree (expires_at);


--
-- Name: index_app_browser_affinities_on_host_and_reference_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_browser_affinities_on_host_and_reference_digest ON public.app_browser_affinities USING btree (host, reference_digest);


--
-- Name: index_app_browser_consents_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_browser_consents_on_expires_at ON public.app_browser_consents USING btree (expires_at);


--
-- Name: index_app_browser_consents_on_host_and_reference_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_browser_consents_on_host_and_reference_digest ON public.app_browser_consents USING btree (host, reference_digest);


--
-- Name: index_app_browser_experiences_on_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_browser_experiences_on_expires_at ON public.app_browser_experiences USING btree (expires_at);


--
-- Name: index_app_browser_experiences_on_host_and_reference_digest; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_browser_experiences_on_host_and_reference_digest ON public.app_browser_experiences USING btree (host, reference_digest);


--
-- Name: index_app_preference_adult_content_gates_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_adult_content_gates_on_option_id ON public.app_preference_adult_content_gates USING btree (option_id);


--
-- Name: index_app_preference_adult_content_gates_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_adult_content_gates_on_preference_id ON public.app_preference_adult_content_gates USING btree (preference_id);


--
-- Name: index_app_preference_browser_bindings_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_browser_bindings_on_preference_id ON public.app_preference_browser_bindings USING btree (preference_id);


--
-- Name: index_app_preference_consent_receipts_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_consent_receipts_on_preference_id ON public.app_preference_consent_receipts USING btree (preference_id);


--
-- Name: index_app_preference_cookies_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_cookies_on_preference_id ON public.app_preference_cookies USING btree (preference_id);


--
-- Name: index_app_preference_currencies_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_currencies_on_option_id ON public.app_preference_currencies USING btree (option_id);


--
-- Name: index_app_preference_currencies_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_currencies_on_preference_id ON public.app_preference_currencies USING btree (preference_id);


--
-- Name: index_app_preference_date_formats_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_date_formats_on_option_id ON public.app_preference_date_formats USING btree (option_id);


--
-- Name: index_app_preference_date_formats_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_date_formats_on_preference_id ON public.app_preference_date_formats USING btree (preference_id);


--
-- Name: index_app_preference_densities_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_densities_on_option_id ON public.app_preference_densities USING btree (option_id);


--
-- Name: index_app_preference_densities_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_densities_on_preference_id ON public.app_preference_densities USING btree (preference_id);


--
-- Name: index_app_preference_languages_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_languages_on_option_id ON public.app_preference_languages USING btree (option_id);


--
-- Name: index_app_preference_languages_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_languages_on_preference_id ON public.app_preference_languages USING btree (preference_id);


--
-- Name: index_app_preference_motions_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_motions_on_option_id ON public.app_preference_motions USING btree (option_id);


--
-- Name: index_app_preference_motions_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_motions_on_preference_id ON public.app_preference_motions USING btree (preference_id);


--
-- Name: index_app_preference_page_sizes_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_page_sizes_on_option_id ON public.app_preference_page_sizes USING btree (option_id);


--
-- Name: index_app_preference_page_sizes_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_page_sizes_on_preference_id ON public.app_preference_page_sizes USING btree (preference_id);


--
-- Name: index_app_preference_regions_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_regions_on_option_id ON public.app_preference_regions USING btree (option_id);


--
-- Name: index_app_preference_regions_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_regions_on_preference_id ON public.app_preference_regions USING btree (preference_id);


--
-- Name: index_app_preference_themes_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_themes_on_option_id ON public.app_preference_themes USING btree (option_id);


--
-- Name: index_app_preference_themes_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_themes_on_preference_id ON public.app_preference_themes USING btree (preference_id);


--
-- Name: index_app_preference_time_formats_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_time_formats_on_option_id ON public.app_preference_time_formats USING btree (option_id);


--
-- Name: index_app_preference_time_formats_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_time_formats_on_preference_id ON public.app_preference_time_formats USING btree (preference_id);


--
-- Name: index_app_preference_timezones_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_timezones_on_option_id ON public.app_preference_timezones USING btree (option_id);


--
-- Name: index_app_preference_timezones_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_timezones_on_preference_id ON public.app_preference_timezones USING btree (preference_id);


--
-- Name: index_app_preference_web_pushes_on_option_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preference_web_pushes_on_option_id ON public.app_preference_web_pushes USING btree (option_id);


--
-- Name: index_app_preference_web_pushes_on_preference_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preference_web_pushes_on_preference_id ON public.app_preference_web_pushes USING btree (preference_id);


--
-- Name: index_app_preferences_on_jti; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preferences_on_jti ON public.app_preferences USING btree (jti);


--
-- Name: index_app_preferences_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_app_preferences_on_public_id ON public.app_preferences USING btree (public_id);


--
-- Name: index_app_preferences_on_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_app_preferences_on_status_id ON public.app_preferences USING btree (status_id);


--
-- Name: app_preferences app_preferences_public_id_immutability; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER app_preferences_public_id_immutability BEFORE UPDATE OF public_id ON public.app_preferences FOR EACH ROW EXECUTE FUNCTION public.prevent_app_preference_public_id_mutation();


--
-- Name: app_preference_languages fk_app_preference_languages_on_option_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_languages
    ADD CONSTRAINT fk_app_preference_languages_on_option_id FOREIGN KEY (option_id) REFERENCES public.app_preference_language_options(id);


--
-- Name: app_preference_regions fk_app_preference_regions_on_option_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_regions
    ADD CONSTRAINT fk_app_preference_regions_on_option_id FOREIGN KEY (option_id) REFERENCES public.app_preference_region_options(id);


--
-- Name: app_preference_themes fk_app_preference_themes_on_option_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_themes
    ADD CONSTRAINT fk_app_preference_themes_on_option_id FOREIGN KEY (option_id) REFERENCES public.app_preference_theme_options(id);


--
-- Name: app_preference_timezones fk_app_preference_timezones_on_option_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezones
    ADD CONSTRAINT fk_app_preference_timezones_on_option_id FOREIGN KEY (option_id) REFERENCES public.app_preference_timezone_options(id);


--
-- Name: app_preferences fk_app_preferences_on_status_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preferences
    ADD CONSTRAINT fk_app_preferences_on_status_id FOREIGN KEY (status_id) REFERENCES public.app_preference_statuses(id);


--
-- Name: app_preference_motions fk_rails_0fb2165200; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motions
    ADD CONSTRAINT fk_rails_0fb2165200 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_cookies fk_rails_1e767a1c3f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_cookies
    ADD CONSTRAINT fk_rails_1e767a1c3f FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id) NOT VALID;


--
-- Name: app_preference_web_pushes fk_rails_2074014ea1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_pushes
    ADD CONSTRAINT fk_rails_2074014ea1 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_motions fk_rails_31c6aac7a8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_motions
    ADD CONSTRAINT fk_rails_31c6aac7a8 FOREIGN KEY (option_id) REFERENCES public.app_preference_motion_options(id);


--
-- Name: app_preference_timezones fk_rails_3a83164d61; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_timezones
    ADD CONSTRAINT fk_rails_3a83164d61 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id) NOT VALID;


--
-- Name: app_preference_consent_receipts fk_rails_4f989999e1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_consent_receipts
    ADD CONSTRAINT fk_rails_4f989999e1 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_currencies fk_rails_67bab0b5bb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currencies
    ADD CONSTRAINT fk_rails_67bab0b5bb FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_time_formats fk_rails_6ef9ba7137; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_formats
    ADD CONSTRAINT fk_rails_6ef9ba7137 FOREIGN KEY (option_id) REFERENCES public.app_preference_time_format_options(id);


--
-- Name: app_preference_densities fk_rails_73485a0193; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_densities
    ADD CONSTRAINT fk_rails_73485a0193 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_languages fk_rails_74e24f1ed5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_languages
    ADD CONSTRAINT fk_rails_74e24f1ed5 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id) NOT VALID;


--
-- Name: app_preference_date_formats fk_rails_7fd41394d2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_formats
    ADD CONSTRAINT fk_rails_7fd41394d2 FOREIGN KEY (option_id) REFERENCES public.app_preference_date_format_options(id);


--
-- Name: app_preference_web_pushes fk_rails_871b90476f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_web_pushes
    ADD CONSTRAINT fk_rails_871b90476f FOREIGN KEY (option_id) REFERENCES public.app_preference_web_push_options(id);


--
-- Name: app_preference_time_formats fk_rails_9cf8a045c5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_time_formats
    ADD CONSTRAINT fk_rails_9cf8a045c5 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_page_sizes fk_rails_a032586f60; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_sizes
    ADD CONSTRAINT fk_rails_a032586f60 FOREIGN KEY (option_id) REFERENCES public.app_preference_page_size_options(id);


--
-- Name: app_preference_densities fk_rails_a7dc6fd833; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_densities
    ADD CONSTRAINT fk_rails_a7dc6fd833 FOREIGN KEY (option_id) REFERENCES public.app_preference_density_options(id);


--
-- Name: app_preference_themes fk_rails_b65e40e97b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_themes
    ADD CONSTRAINT fk_rails_b65e40e97b FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id) NOT VALID;


--
-- Name: app_preference_page_sizes fk_rails_c926d3d05c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_page_sizes
    ADD CONSTRAINT fk_rails_c926d3d05c FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_browser_bindings fk_rails_ca2095cdf9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_browser_bindings
    ADD CONSTRAINT fk_rails_ca2095cdf9 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_date_formats fk_rails_d016a575d7; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_date_formats
    ADD CONSTRAINT fk_rails_d016a575d7 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_currencies fk_rails_dbc576da9d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_currencies
    ADD CONSTRAINT fk_rails_dbc576da9d FOREIGN KEY (option_id) REFERENCES public.app_preference_currency_options(id);


--
-- Name: app_preference_regions fk_rails_ebeda50e04; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_regions
    ADD CONSTRAINT fk_rails_ebeda50e04 FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id) NOT VALID;


--
-- Name: app_preference_adult_content_gates fk_rails_ec66ff128b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gates
    ADD CONSTRAINT fk_rails_ec66ff128b FOREIGN KEY (preference_id) REFERENCES public.app_preferences(id);


--
-- Name: app_preference_adult_content_gates fk_rails_fa06c3d75d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_preference_adult_content_gates
    ADD CONSTRAINT fk_rails_fa06c3d75d FOREIGN KEY (option_id) REFERENCES public.app_preference_adult_content_gate_options(id);


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261129235000'),
('20261031220000'),
('20261031201205'),
('20261031191202'),
('20261020130001'),
('20261020130000'),
('20261013035713'),
('20261012090001'),
('20261012090000'),
('20260921133000'),
('20260702000000'),
('20260612000001'),
('20260530120000'),
('20260530031000'),
('20260526120200'),
('20260526090000'),
('20260518044245'),
('20260518030000');

