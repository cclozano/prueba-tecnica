INSERT INTO users (dni, name) VALUES ('0123456789', 'usuario 1') ON CONFLICT (dni) DO NOTHING;
INSERT INTO users (dni, name) VALUES ('0234567891', 'usuario 2') ON CONFLICT (dni) DO NOTHING;
INSERT INTO users (dni, name) VALUES ('0345678912', 'usuario 3') ON CONFLICT (dni) DO NOTHING;
