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
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN key SET (pg_attver=131126776);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN value SET (pg_attver=131126776);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN created_at SET (pg_attver=131126776);
ALTER TABLE ONLY public.ar_internal_metadata ALTER COLUMN updated_at SET (pg_attver=131126776);


--
-- Name: client_notification_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.client_notification_records (
    id bigint CONSTRAINT user_notifications_id_not_null NOT NULL,
    public_id character varying(21) DEFAULT ''::character varying CONSTRAINT user_notifications_public_id_not_null NOT NULL,
    user_id bigint CONSTRAINT user_notifications_user_id_not_null NOT NULL,
    created_at timestamp(6) with time zone CONSTRAINT user_notifications_created_at_not_null NOT NULL,
    updated_at timestamp(6) with time zone CONSTRAINT user_notifications_updated_at_not_null NOT NULL,
    CONSTRAINT chk_client_notification_records_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.client_notification_records ALTER COLUMN id SET (pg_attver=131147928);
ALTER TABLE ONLY public.client_notification_records ALTER COLUMN public_id SET (pg_attver=131217584);
ALTER TABLE ONLY public.client_notification_records ALTER COLUMN user_id SET (pg_attver=131217584);
ALTER TABLE ONLY public.client_notification_records ALTER COLUMN created_at SET (pg_attver=131217584);
ALTER TABLE ONLY public.client_notification_records ALTER COLUMN updated_at SET (pg_attver=131217584);


--
-- Name: client_notification_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.client_notification_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: client_notification_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.client_notification_records_id_seq OWNED BY public.client_notification_records.id;


--
-- Name: member_notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_notifications (
    id bigint NOT NULL,
    public_id character varying(21) DEFAULT ''::character varying NOT NULL,
    user_notification_id bigint NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT chk_member_notifications_pid CHECK ((char_length((public_id)::text) = 21))
);
ALTER TABLE ONLY public.member_notifications ALTER COLUMN id SET (pg_attver=131174856);
ALTER TABLE ONLY public.member_notifications ALTER COLUMN public_id SET (pg_attver=131236008);
ALTER TABLE ONLY public.member_notifications ALTER COLUMN user_notification_id SET (pg_attver=131236008);
ALTER TABLE ONLY public.member_notifications ALTER COLUMN created_at SET (pg_attver=131236008);
ALTER TABLE ONLY public.member_notifications ALTER COLUMN updated_at SET (pg_attver=131236008);


--
-- Name: member_notifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_notifications_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: member_notifications_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_notifications_id_seq OWNED BY public.member_notifications.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);
ALTER TABLE ONLY public.schema_migrations ALTER COLUMN version SET (pg_attver=131112040);


--
-- Name: client_notification_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_notification_records ALTER COLUMN id SET DEFAULT nextval('public.client_notification_records_id_seq'::regclass);


--
-- Name: member_notifications id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_notifications ALTER COLUMN id SET DEFAULT nextval('public.member_notifications_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: client_notification_records client_notification_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client_notification_records
    ADD CONSTRAINT client_notification_records_pkey PRIMARY KEY (id);


--
-- Name: member_notifications member_notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_notifications
    ADD CONSTRAINT member_notifications_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: index_client_notification_records_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_client_notification_records_on_public_id ON public.client_notification_records USING btree (public_id);


--
-- Name: index_client_notification_records_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_client_notification_records_on_user_id ON public.client_notification_records USING btree (user_id);


--
-- Name: index_member_notifications_on_public_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_member_notifications_on_public_id ON public.member_notifications USING btree (public_id);


--
-- Name: index_member_notifications_on_user_notification_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_member_notifications_on_user_notification_id ON public.member_notifications USING btree (user_notification_id);


--
-- Name: member_notifications fk_rails_1491caec8a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_notifications
    ADD CONSTRAINT fk_rails_1491caec8a FOREIGN KEY (user_notification_id) REFERENCES public.client_notification_records(id) ON DELETE CASCADE NOT VALID;


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261020130001'),
('20261020130000'),
('20261012092104'),
('20261012092004'),
('20260612000001'),
('20260520143001'),
('20260507000000');

