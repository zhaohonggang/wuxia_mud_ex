--
-- PostgreSQL database dump
--

\restrict LYsxafkti28r3bTcZqMiUzky9Zo9HDqILnv7MqgJj3qpVSc1cFmULhVLx9HlmbA

-- Dumped from database version 12.22
-- Dumped by pg_dump version 18.1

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
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

-- *not* creating schema, since initdb creates it


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: analectas; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analectas (
    id bigint NOT NULL,
    year integer NOT NULL,
    subject character varying(255) NOT NULL,
    author_name character varying(255) NOT NULL,
    author_id character varying(255) NOT NULL,
    content text NOT NULL,
    board character varying(255) NOT NULL,
    "time" integer NOT NULL,
    source_board character varying(255),
    source_note_index integer,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: analectas_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.analectas_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: analectas_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.analectas_id_seq OWNED BY public.analectas.id;


--
-- Name: api_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_keys (
    token uuid NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: character_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.character_metadata (
    id bigint NOT NULL,
    character_id bigint NOT NULL,
    str integer DEFAULT 20 NOT NULL,
    dex integer DEFAULT 20 NOT NULL,
    con integer DEFAULT 20 NOT NULL,
    "int" integer DEFAULT 20 NOT NULL,
    combat_exp integer DEFAULT 0 NOT NULL,
    potential integer DEFAULT 100 NOT NULL,
    max_neili integer DEFAULT 200 NOT NULL,
    skills jsonb DEFAULT '{}'::jsonb NOT NULL,
    mapped jsonb DEFAULT '{}'::jsonb NOT NULL,
    performs character varying(255)[] DEFAULT ARRAY[]::character varying[] NOT NULL,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL,
    inventory jsonb[] DEFAULT ARRAY[]::jsonb[] NOT NULL,
    equipment jsonb DEFAULT '{}'::jsonb NOT NULL,
    coins integer DEFAULT 100 NOT NULL,
    score integer DEFAULT 0 NOT NULL,
    weiwang integer DEFAULT 0 NOT NULL,
    gongxian integer DEFAULT 0 NOT NULL,
    shen integer DEFAULT 0 NOT NULL,
    family jsonb DEFAULT '{}'::jsonb NOT NULL,
    learned_points integer DEFAULT 0,
    max_jingli integer DEFAULT 0,
    nickname text,
    title text DEFAULT ''::text,
    option jsonb DEFAULT '{}'::jsonb,
    alias_commands jsonb DEFAULT '{}'::jsonb,
    bag jsonb DEFAULT '{}'::jsonb,
    bank_coins integer DEFAULT 0 NOT NULL,
    quest jsonb DEFAULT '{}'::jsonb,
    league jsonb DEFAULT '{}'::jsonb,
    brothers jsonb[] DEFAULT ARRAY[]::jsonb[],
    spouse jsonb DEFAULT '{}'::jsonb,
    schedule character varying(255),
    tianshu_books jsonb DEFAULT '{}'::jsonb,
    jifen integer DEFAULT 0,
    gender character varying(255) DEFAULT '男性'::character varying NOT NULL,
    marks jsonb DEFAULT '{}'::jsonb,
    env jsonb DEFAULT '{}'::jsonb,
    personality character varying(255),
    per integer DEFAULT 20,
    kar integer DEFAULT 0,
    setup_done boolean DEFAULT false,
    guilty integer DEFAULT 0,
    pks integer DEFAULT 0,
    mks integer DEFAULT 0,
    wpk integer DEFAULT 0,
    wpk_good integer DEFAULT 0,
    wpk_bad integer DEFAULT 0,
    wpk_notgood integer DEFAULT 0,
    wpk_notbad integer DEFAULT 0,
    pig_played integer DEFAULT 0,
    pig_score integer DEFAULT 0,
    pig_head integer DEFAULT 0
);


--
-- Name: character_metadata_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.character_metadata_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: character_metadata_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.character_metadata_id_seq OWNED BY public.character_metadata.id;


--
-- Name: characters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.characters (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL,
    wiz_level integer DEFAULT 0 NOT NULL
);


--
-- Name: characters_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.characters_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: characters_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.characters_id_seq OWNED BY public.characters.id;


--
-- Name: news; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.news (
    id bigint NOT NULL,
    title character varying(255) NOT NULL,
    author_name character varying(255) NOT NULL,
    author_id character varying(255) NOT NULL,
    content text NOT NULL,
    "time" integer NOT NULL,
    category character varying(255) DEFAULT 'general'::character varying,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: news_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.news_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: news_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.news_id_seq OWNED BY public.news.id;


--
-- Name: playable_characters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.playable_characters (
    id bigint NOT NULL,
    character_id bigint NOT NULL,
    user_id bigint NOT NULL,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: playable_characters_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.playable_characters_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: playable_characters_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.playable_characters_id_seq OWNED BY public.playable_characters.id;


--
-- Name: room_staged_changes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room_staged_changes (
    id uuid NOT NULL,
    struct_id bigint NOT NULL,
    attribute character varying(255) NOT NULL,
    value bytea,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rooms (
    id bigint NOT NULL,
    zone_id bigint NOT NULL,
    key character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    description text NOT NULL,
    listen text NOT NULL,
    features jsonb[] DEFAULT '{}'::jsonb[] NOT NULL,
    map_color character varying(255) DEFAULT 'gray'::character varying NOT NULL,
    map_icon character varying(255) DEFAULT 'default'::character varying NOT NULL,
    x integer NOT NULL,
    y integer NOT NULL,
    z integer NOT NULL,
    notes text,
    live_at timestamp(0) without time zone,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: rooms_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rooms_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rooms_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rooms_id_seq OWNED BY public.rooms.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version bigint NOT NULL,
    inserted_at timestamp(0) without time zone
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    role character varying(255) DEFAULT 'player'::character varying NOT NULL,
    username character varying(255) NOT NULL,
    email character varying(255) NOT NULL,
    password_hash character varying(255) NOT NULL,
    token uuid NOT NULL,
    email_verification_token uuid,
    email_verified_at timestamp(0) without time zone,
    password_reset_token uuid,
    password_reset_expires_at timestamp(0) without time zone,
    avatar_key uuid,
    avatar_extension character varying(255),
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: zone_staged_changes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.zone_staged_changes (
    id uuid NOT NULL,
    struct_id bigint NOT NULL,
    attribute character varying(255) NOT NULL,
    value bytea,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL
);


--
-- Name: zones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.zones (
    id bigint NOT NULL,
    key character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    live_at timestamp(0) without time zone,
    inserted_at timestamp(0) without time zone NOT NULL,
    updated_at timestamp(0) without time zone NOT NULL,
    graveyard_id bigint
);


--
-- Name: zones_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.zones_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: zones_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.zones_id_seq OWNED BY public.zones.id;


--
-- Name: analectas id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analectas ALTER COLUMN id SET DEFAULT nextval('public.analectas_id_seq'::regclass);


--
-- Name: character_metadata id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.character_metadata ALTER COLUMN id SET DEFAULT nextval('public.character_metadata_id_seq'::regclass);


--
-- Name: characters id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.characters ALTER COLUMN id SET DEFAULT nextval('public.characters_id_seq'::regclass);


--
-- Name: news id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.news ALTER COLUMN id SET DEFAULT nextval('public.news_id_seq'::regclass);


--
-- Name: playable_characters id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.playable_characters ALTER COLUMN id SET DEFAULT nextval('public.playable_characters_id_seq'::regclass);


--
-- Name: rooms id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms ALTER COLUMN id SET DEFAULT nextval('public.rooms_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: zones id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zones ALTER COLUMN id SET DEFAULT nextval('public.zones_id_seq'::regclass);


--
-- Name: analectas analectas_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analectas
    ADD CONSTRAINT analectas_pkey PRIMARY KEY (id);


--
-- Name: character_metadata character_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.character_metadata
    ADD CONSTRAINT character_metadata_pkey PRIMARY KEY (id);


--
-- Name: characters characters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.characters
    ADD CONSTRAINT characters_pkey PRIMARY KEY (id);


--
-- Name: news news_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.news
    ADD CONSTRAINT news_pkey PRIMARY KEY (id);


--
-- Name: playable_characters playable_characters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.playable_characters
    ADD CONSTRAINT playable_characters_pkey PRIMARY KEY (id);


--
-- Name: room_staged_changes room_staged_changes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_staged_changes
    ADD CONSTRAINT room_staged_changes_pkey PRIMARY KEY (id);


--
-- Name: rooms rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms
    ADD CONSTRAINT rooms_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: zone_staged_changes zone_staged_changes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zone_staged_changes
    ADD CONSTRAINT zone_staged_changes_pkey PRIMARY KEY (id);


--
-- Name: zones zones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zones
    ADD CONSTRAINT zones_pkey PRIMARY KEY (id);


--
-- Name: analectas_author_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analectas_author_id_index ON public.analectas USING btree (author_id);


--
-- Name: analectas_time_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analectas_time_index ON public.analectas USING btree ("time");


--
-- Name: analectas_year_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analectas_year_index ON public.analectas USING btree (year);


--
-- Name: api_keys_token_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX api_keys_token_index ON public.api_keys USING btree (token);


--
-- Name: character_metadata_character_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX character_metadata_character_id_index ON public.character_metadata USING btree (character_id);


--
-- Name: news_author_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX news_author_id_index ON public.news USING btree (author_id);


--
-- Name: news_time_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX news_time_index ON public.news USING btree ("time");


--
-- Name: news_title_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX news_title_index ON public.news USING btree (title);


--
-- Name: room_staged_changes_struct_id_attribute_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX room_staged_changes_struct_id_attribute_index ON public.room_staged_changes USING btree (struct_id, attribute);


--
-- Name: rooms_key_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX rooms_key_index ON public.rooms USING btree (key);


--
-- Name: users_lower_email_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX users_lower_email_index ON public.users USING btree (lower((email)::text));


--
-- Name: users_lower_username_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX users_lower_username_index ON public.users USING btree (lower((username)::text));


--
-- Name: zone_staged_changes_struct_id_attribute_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX zone_staged_changes_struct_id_attribute_index ON public.zone_staged_changes USING btree (struct_id, attribute);


--
-- Name: zones_key_index; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX zones_key_index ON public.zones USING btree (key);


--
-- Name: character_metadata character_metadata_character_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.character_metadata
    ADD CONSTRAINT character_metadata_character_id_fkey FOREIGN KEY (character_id) REFERENCES public.characters(id);


--
-- Name: playable_characters playable_characters_character_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.playable_characters
    ADD CONSTRAINT playable_characters_character_id_fkey FOREIGN KEY (character_id) REFERENCES public.characters(id);


--
-- Name: playable_characters playable_characters_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.playable_characters
    ADD CONSTRAINT playable_characters_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: room_staged_changes room_staged_changes_struct_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_staged_changes
    ADD CONSTRAINT room_staged_changes_struct_id_fkey FOREIGN KEY (struct_id) REFERENCES public.rooms(id);


--
-- Name: rooms rooms_zone_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rooms
    ADD CONSTRAINT rooms_zone_id_fkey FOREIGN KEY (zone_id) REFERENCES public.zones(id);


--
-- Name: zone_staged_changes zone_staged_changes_struct_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zone_staged_changes
    ADD CONSTRAINT zone_staged_changes_struct_id_fkey FOREIGN KEY (struct_id) REFERENCES public.zones(id);


--
-- Name: zones zones_graveyard_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zones
    ADD CONSTRAINT zones_graveyard_id_fkey FOREIGN KEY (graveyard_id) REFERENCES public.rooms(id);


--
-- PostgreSQL database dump complete
--

\unrestrict LYsxafkti28r3bTcZqMiUzky9Zo9HDqILnv7MqgJj3qpVSc1cFmULhVLx9HlmbA

INSERT INTO public."schema_migrations" (version) VALUES (20191115190040);
INSERT INTO public."schema_migrations" (version) VALUES (20201030004259);
INSERT INTO public."schema_migrations" (version) VALUES (20201104125713);
INSERT INTO public."schema_migrations" (version) VALUES (20201222021706);
INSERT INTO public."schema_migrations" (version) VALUES (20210108174747);
INSERT INTO public."schema_migrations" (version) VALUES (20260822000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260824000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260824120000);
INSERT INTO public."schema_migrations" (version) VALUES (20260824130000);
INSERT INTO public."schema_migrations" (version) VALUES (20260826120000);
INSERT INTO public."schema_migrations" (version) VALUES (20260826150000);
INSERT INTO public."schema_migrations" (version) VALUES (20260827000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260830000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260830010000);
INSERT INTO public."schema_migrations" (version) VALUES (20260831020000);
INSERT INTO public."schema_migrations" (version) VALUES (20260901000001);
INSERT INTO public."schema_migrations" (version) VALUES (20260901000002);
INSERT INTO public."schema_migrations" (version) VALUES (20260901000003);
INSERT INTO public."schema_migrations" (version) VALUES (20260902000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260903000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260904000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260905000000);
INSERT INTO public."schema_migrations" (version) VALUES (20260906000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261003000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261004000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261018000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261019000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261109000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261117000000);
INSERT INTO public."schema_migrations" (version) VALUES (20261209000000);
