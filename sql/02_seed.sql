-- =====================================================================
--  Тестовые данные. Справочники заполняются вручную, остальное
--  генерируется (generate_series + random с фиксированным seed),
--  чтобы объёма хватило для осмысленного EXPLAIN ANALYZE:
--  5 000 покупателей, 2 000 книг, 60 000 заказов, ~150 000 позиций.
-- =====================================================================
SET search_path TO bookstore;
SELECT setseed(0.42);

-- Категории (2 уровня)
INSERT INTO categories (name, parent_category_id) VALUES
 ('Художественная литература', NULL),   -- 1
 ('Нон-фикшн', NULL),                   -- 2
 ('Детская литература', NULL),          -- 3
 ('Учебная литература', NULL),          -- 4
 ('Классика', 1), ('Фантастика', 1), ('Детективы', 1), ('Фэнтези', 1),
 ('Бизнес', 2), ('Психология', 2), ('История', 2), ('Наука', 2),
 ('Сказки', 3), ('Энциклопедии для детей', 3),
 ('Программирование', 4), ('Математика', 4), ('Иностранные языки', 4);

INSERT INTO publishers (name, country, website) VALUES
 ('Эксмо', 'Россия', 'eksmo.ru'),
 ('АСТ', 'Россия', 'ast.ru'),
 ('МИФ', 'Россия', 'mann-ivanov-ferber.ru'),
 ('Питер', 'Россия', 'piter.com'),
 ('Азбука', 'Россия', 'azbooka.ru'),
 ('Альпина Паблишер', 'Россия', 'alpinabook.ru'),
 ('Росмэн', 'Россия', 'rosman.ru'),
 ('БХВ-Петербург', 'Россия', 'bhv.ru'),
 ('Corpus', 'Россия', NULL),
 ('O''Reilly Media', 'США', 'oreilly.com');

-- Авторы: 300 шт. из комбинаций имён и фамилий
INSERT INTO authors (first_name, last_name, birth_year, country)
SELECT (ARRAY['Александр','Михаил','Анна','Мария','Лев','Фёдор','Елена','Сергей','Ольга','Дмитрий',
              'Татьяна','Иван','Наталья','Андрей','Виктор'])[1 + (g % 15)],
       (ARRAY['Пушкин','Булгаков','Толстой','Достоевский','Чехов','Ахматова','Лукьяненко','Пелевин',
              'Улицкая','Акунин','Стругацкий','Гончаров','Тургенев','Набоков','Шолохов','Платонов',
              'Ремарк','Оруэлл','Кинг','Роулинг'])[1 + (g % 20)] || CASE WHEN g > 20 THEN '-' || g ELSE '' END,
       (1800 + (random() * 190)::int)::smallint,
       (ARRAY['Россия','Россия','Россия','США','Великобритания','Германия'])[1 + (g % 6)]
FROM generate_series(1, 300) AS g;

-- Книги: 2 000 шт., только в подкатегориях (id 5..17)
INSERT INTO books (isbn, title, category_id, publisher_id, publish_year, pages, price, stock_quantity)
SELECT '978-5-' || lpad(g::text, 4, '0') || '-' || lpad((g * 7 % 10000)::text, 4, '0') || '-' || (g % 10),
       (ARRAY['Тайна','Путь','Сердце','Тень','Город','Код','Мир','Искусство','Основы','История'])[1 + (g % 10)]
         || ' ' ||
       (ARRAY['ветра','разума','времени','звёзд','данных','успеха','океана','империи','науки','мечты'])[1 + (g / 10 % 10)]
         || ', том ' || g,
       5 + (g % 13),
       1 + (g % 10),
       (1990 + (random() * 35)::int)::smallint,
       (80 + (random() * 900)::int)::smallint,
       round((200 + random() * 2300)::numeric, -1),
       (random() * 200)::int
FROM generate_series(1, 2000) AS g;

-- Авторство: у каждой книги 1 автор, у каждой 5-й — соавтор
INSERT INTO book_authors (book_id, author_id, author_order)
SELECT b, 1 + (b * 13 % 300), 1 FROM generate_series(1, 2000) b;
INSERT INTO book_authors (book_id, author_id, author_order)
SELECT b, 1 + ((b * 13 + 7) % 300), 2 FROM generate_series(5, 2000, 5) b;

-- Покупатели: 5 000
INSERT INTO customers (first_name, last_name, email, phone, birth_date, registered_at)
SELECT (ARRAY['Иван','Пётр','Анна','Мария','Олег','Ирина','Алексей','Екатерина','Никита','Софья'])[1 + (g % 10)],
       (ARRAY['Иванов','Петров','Сидоров','Смирнов','Кузнецов','Попов','Волков','Соколов','Лебедев','Козлов'])[1 + (g / 10 % 10)]
         || CASE WHEN g % 10 IN (2,3,5,7,9) THEN 'а' ELSE '' END,
       'user' || g || '@mail.ru',
       '+7900' || lpad(g::text, 7, '0'),
       DATE '1960-01-01' + (random() * 16000)::int,
       TIMESTAMP '2022-01-01' + random() * INTERVAL '900 days'
FROM generate_series(1, 5000) AS g;

-- Адреса: основной у каждого + дополнительный у каждого 4-го
INSERT INTO addresses (customer_id, city, street, house, apartment, postal_code, is_default)
SELECT c,
       (ARRAY['Москва','Санкт-Петербург','Казань','Новосибирск','Екатеринбург','Нижний Новгород','Самара'])[1 + (c % 7)],
       (ARRAY['ул. Ленина','пр. Мира','ул. Гагарина','ул. Пушкина','Невский пр.'])[1 + (c % 5)],
       (1 + c % 120)::text, (1 + c % 300)::text,
       lpad((100000 + c * 37 % 900000)::text, 6, '0'),
       TRUE
FROM generate_series(1, 5000) c;
INSERT INTO addresses (customer_id, city, street, house, postal_code, is_default)
SELECT c, 'Москва', 'ул. Тверская', (1 + c % 40)::text, '125009', FALSE
FROM generate_series(4, 5000, 4) c;

-- Заказы: 60 000 за 2023–2025 годы
INSERT INTO orders (customer_id, address_id, order_date, status)
SELECT cust,
       cust,                                -- основной адрес покупателя имеет тот же id
       TIMESTAMP '2023-01-01' + random() * INTERVAL '1095 days',
       CASE WHEN r < 0.05 THEN 'cancelled'
            WHEN r < 0.10 THEN 'new'
            WHEN r < 0.20 THEN 'paid'
            WHEN r < 0.30 THEN 'shipped'
            ELSE 'delivered' END
FROM (SELECT 1 + floor(power(random(), 1.6) * 5000)::int AS cust, random() AS r
      FROM generate_series(1, 60000)) s;

-- Позиции заказа: 1–4 разные книги на заказ, цена = цена книги на момент покупки
INSERT INTO order_items (order_id, book_id, quantity, unit_price, discount)
SELECT o.order_id, b.book_id,
       1 + (random() * 2)::int,
       b.price,
       (ARRAY[0, 0, 0, 0.05, 0.10, 0.15])[1 + (random() * 5)::int]
FROM orders o
CROSS JOIN LATERAL (
    SELECT DISTINCT 1 + floor(power(random(), 2.0) * 2000)::int AS book_id
    FROM generate_series(1, 1 + (o.order_id % 4)) WHERE o.order_id > 0
) pick
JOIN books b ON b.book_id = pick.book_id;

-- Оплаты: для всех заказов, кроме новых
INSERT INTO payments (order_id, amount, method, status, paid_at)
SELECT o.order_id,
       t.total,
       (ARRAY['card','card','card','sbp','sbp','wallet','cash'])[1 + (o.order_id % 7)],
       CASE o.status WHEN 'cancelled' THEN 'refunded' ELSE 'completed' END,
       o.order_date + INTERVAL '15 minutes'
FROM orders o
JOIN (SELECT order_id, round(sum(quantity * unit_price * (1 - discount)), 2) AS total
      FROM order_items GROUP BY order_id) t USING (order_id)
WHERE o.status <> 'new';

-- Отзывы: ~12 000
INSERT INTO reviews (book_id, customer_id, rating, comment, created_at)
SELECT DISTINCT ON (oi.book_id, o.customer_id)
       oi.book_id, o.customer_id,
       LEAST(5, GREATEST(1, round(3.8 + (random() - 0.5) * 3)))::smallint,
       (ARRAY['Отличная книга!','Читается на одном дыхании','Неплохо','Ожидал большего',NULL])[1 + (random() * 4)::int],
       o.order_date + INTERVAL '10 days'
FROM orders o JOIN order_items oi USING (order_id)
WHERE o.status = 'delivered' AND random() < 0.12;

ANALYZE;
