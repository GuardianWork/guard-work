ALTER TABLE candidate_profiles
    ADD COLUMN about TEXT;

ALTER TABLE candidate_profiles
    ADD CONSTRAINT ck_candidate_profiles_about_length
    CHECK (about IS NULL OR char_length(about) <= 1000);
