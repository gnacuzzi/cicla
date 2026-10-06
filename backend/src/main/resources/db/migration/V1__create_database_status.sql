CREATE TABLE database_status (
    id INTEGER PRIMARY KEY,
    message VARCHAR(100) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO database_status (id, message)
VALUES (1, 'Cicla database ready');
