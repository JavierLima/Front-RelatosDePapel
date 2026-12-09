-- Datos iniciales del catálogo (microservicio catalogue, base catalogue_db en RDS).
--
-- La tabla `books` la crea Hibernate (spring.jpa.hibernate.ddl-auto=update) la
-- primera vez que arranca catalogue: ejecuta este script DESPUÉS de levantar el
-- backend al menos una vez.
--
-- Es idempotente: solo inserta los libros cuyo `isbn` no existe todavía.
-- Los valores de `isbn` son códigos internos de ejemplo (RDP-0001...), no ISBN
-- reales. `publication_date` usa el 1 de enero del año de primera publicación.
--
-- Ejecución desde la instancia del backend (no hace falta instalar el cliente):
--   sudo docker run --rm -i mysql:8.0 \
--     mysql -h "$RDS_ENDPOINT" -u "$DB_USER" -p catalogue_db < deploy/sql/seed-catalogue.sql

USE catalogue_db;

CREATE TEMPORARY TABLE seed_books (
    title            VARCHAR(255) NOT NULL,
    author           VARCHAR(255) NOT NULL,
    publication_date DATE         NOT NULL,
    category         VARCHAR(255) NOT NULL,
    isbn             VARCHAR(255) NOT NULL,
    rating           INT          NOT NULL,
    visible          BOOLEAN      NOT NULL,
    stock            INT          NOT NULL,
    price            DOUBLE       NOT NULL
);

INSERT INTO seed_books (title, author, publication_date, category, isbn, rating, visible, stock, price) VALUES
('Don Quijote de la Mancha',                       'Miguel de Cervantes',       '1605-01-01', 'Clásico',         'RDP-0001', 5, TRUE, 40, 24.95),
('Cien años de soledad',                           'Gabriel García Márquez',    '1967-01-01', 'Novela',          'RDP-0002', 5, TRUE, 50, 21.90),
('La sombra del viento',                           'Carlos Ruiz Zafón',         '2001-01-01', 'Misterio',        'RDP-0003', 4, TRUE, 35, 19.90),
('1984',                                           'George Orwell',             '1949-01-01', 'Ciencia ficción', 'RDP-0004', 5, TRUE, 60, 12.95),
('Un mundo feliz',                                 'Aldous Huxley',             '1932-01-01', 'Ciencia ficción', 'RDP-0005', 4, TRUE, 30, 11.95),
('Fahrenheit 451',                                 'Ray Bradbury',              '1953-01-01', 'Ciencia ficción', 'RDP-0006', 4, TRUE, 30, 10.95),
('El nombre de la rosa',                           'Umberto Eco',               '1980-01-01', 'Misterio',        'RDP-0007', 5, TRUE, 25, 14.95),
('Orgullo y prejuicio',                            'Jane Austen',               '1813-01-01', 'Clásico',         'RDP-0008', 4, TRUE, 30, 9.95),
('Crimen y castigo',                               'Fiódor Dostoyevski',        '1866-01-01', 'Clásico',         'RDP-0009', 5, TRUE, 20, 15.50),
('El señor de los anillos: La comunidad del anillo','J. R. R. Tolkien',         '1954-01-01', 'Fantasía',        'RDP-0010', 5, TRUE, 45, 22.00),
('El hobbit',                                      'J. R. R. Tolkien',          '1937-01-01', 'Fantasía',        'RDP-0011', 5, TRUE, 45, 13.95),
('Rayuela',                                        'Julio Cortázar',            '1963-01-01', 'Novela',          'RDP-0012', 4, TRUE, 20, 16.90),
('La casa de los espíritus',                       'Isabel Allende',            '1982-01-01', 'Novela',          'RDP-0013', 4, TRUE, 30, 17.50),
('Ficciones',                                      'Jorge Luis Borges',         '1944-01-01', 'Relatos',         'RDP-0014', 5, TRUE, 25, 11.50),
('Pedro Páramo',                                   'Juan Rulfo',                '1955-01-01', 'Novela',          'RDP-0015', 4, TRUE, 25, 9.50),
('El principito',                                  'Antoine de Saint-Exupéry',  '1943-01-01', 'Infantil',        'RDP-0016', 5, TRUE, 70, 8.95),
('Asesinato en el Orient Express',                 'Agatha Christie',           '1934-01-01', 'Misterio',        'RDP-0017', 4, TRUE, 40, 10.50),
('Sapiens: De animales a dioses',                  'Yuval Noah Harari',         '2011-01-01', 'Ensayo',          'RDP-0018', 4, TRUE, 35, 23.90),
('Dune',                                           'Frank Herbert',             '1965-01-01', 'Ciencia ficción', 'RDP-0019', 5, TRUE, 30, 19.95),
('La metamorfosis',                                'Franz Kafka',               '1915-01-01', 'Relatos',         'RDP-0020', 4, TRUE, 40, 7.95);

INSERT INTO books (title, author, publication_date, category, isbn, rating, visible, stock, price)
SELECT s.title, s.author, s.publication_date, s.category, s.isbn, s.rating, s.visible, s.stock, s.price
FROM seed_books s
WHERE NOT EXISTS (SELECT 1 FROM books b WHERE b.isbn = s.isbn);

DROP TEMPORARY TABLE seed_books;

SELECT COUNT(*) AS total_libros FROM books;
