# Нормализация модели: 0НФ → 1НФ → 2НФ → 3НФ

## Исходное состояние (ненормализованная форма, 0НФ)

Допустим, магазин начинал вести учёт в одной таблице (как в Excel). Одна строка — один заказ:

| order_id | order_date | customer | email | phones | address | books | authors | categories | publisher | qty | prices | payment |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 101 | 2025-12-01 | Анна Петрова | anna@mail.ru | +7900111, +7900222 | Москва, ул. Ленина 5-12, 125009 | «Мастер и Маргарита», «Пикник на обочине» | Булгаков; А. Стругацкий, Б. Стругацкий | Классика (Худ. лит.), Фантастика (Худ. лит.) | Азбука (Россия), АСТ (Россия) | 1, 2 | 450, 390 | карта, оплачен 01.12 |
| 102 | 2025-12-02 | Анна Петрова | anna@mail.ru | +7900111, +7900222 | Москва, ул. Ленина 5-12, 125009 | «Мастер и Маргарита» | Булгаков | Классика (Худ. лит.) | Азбука (Россия) | 1 | 470 | — |

**Проблемы:**

* в ячейках несколько значений (`books`, `authors`, `phones`, `qty`) — нельзя выбрать «все заказы
  книги X» без разбора строк, нельзя поставить ограничение `qty > 0`;
* соответствие «книга ↔ количество ↔ цена» держится только на порядке элементов в списке;
* данные покупателя и книги многократно повторяются.

## Шаг 1. Первая нормальная форма (1НФ)

**Правило:** все атрибуты атомарны, нет повторяющихся групп, у каждой строки есть ключ.

**Что сделали:**

* разделили списки книг: одна строка = одна книга в заказе;
* разделили авторов: одна строка = один автор книги (у «Пикника» — две строки);
* адрес разбили на атомарные поля `city, street, house, apartment, postal_code`;
* ФИО разбили на `first_name, last_name`; оставили один телефон (основной);
* категорию разделили на `category_name` и `parent_category`, издательство — на `publisher_name`, `publisher_country`.

| order_id | book_id | author_id | order_date | first_name | last_name | email | phone | city | street | … | title | author_name | category_name | parent_category | publisher_name | publisher_country | price | qty | unit_price | pay_method | pay_status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 101 | 1 | 10 | 2025-12-01 | Анна | Петрова | anna@mail.ru | +7900111 | Москва | ул. Ленина | … | Мастер и Маргарита | М. Булгаков | Классика | Худ. лит. | Азбука | Россия | 470 | 1 | 450 | card | completed |
| 101 | 2 | 11 | 2025-12-01 | Анна | Петрова | … | | | | … | Пикник на обочине | А. Стругацкий | Фантастика | Худ. лит. | АСТ | Россия | 390 | 2 | 390 | card | completed |
| 101 | 2 | 12 | 2025-12-01 | Анна | Петрова | … | | | | … | Пикник на обочине | Б. Стругацкий | Фантастика | Худ. лит. | АСТ | Россия | 390 | 2 | 390 | card | completed |

**Первичный ключ:** составной (`order_id`, `book_id`, `author_id`).

**Обоснование.** Теперь каждое значение можно проверить ограничением, проиндексировать и
использовать в `WHERE`/`JOIN`. Но избыточность выросла: дата заказа и данные покупателя
повторяются для каждой книги и каждого автора — это аномалии обновления (сменил email —
правь десятки строк), вставки (нельзя завести книгу, пока её не купили) и удаления
(удалили единственный заказ — потеряли сведения о книге).

## Шаг 2. Вторая нормальная форма (2НФ)

**Правило:** 1НФ + каждый неключевой атрибут зависит от **всего** составного ключа, а не от его части.

Функциональные зависимости в таблице 1НФ:

| Зависимость | От чего зависит | Вывод |
|---|---|---|
| `order_date, first_name, last_name, email, city, …, pay_method, pay_status` | только от `order_id` | частичная → выносим в **orders** |
| `title, isbn, price, category_name, parent_category, publisher_name, publisher_country` | только от `book_id` | частичная → выносим в **books** |
| `author_name, birth_year` | только от `author_id` | частичная → выносим в **authors** |
| `qty, unit_price, discount` | от (`order_id`, `book_id`) | часть ключа без автора → **order_items** |
| `author_order` | от (`book_id`, `author_id`) | → **book_authors** |

Результат 2НФ:

* **orders**(`order_id` PK, order_date, status, first_name, last_name, email, phone, city, street, house, postal_code, pay_method, pay_status, paid_at)
* **order_items**(`order_id`, `book_id` — PK, qty, unit_price, discount)
* **books**(`book_id` PK, isbn, title, price, category_name, parent_category, publisher_name, publisher_country)
* **authors**(`author_id` PK, first_name, last_name, birth_year)
* **book_authors**(`book_id`, `author_id` — PK, author_order)

**Обоснование.** Факт «книга X в заказе Y в количестве N» хранится один раз, книгу можно
завести до первой продажи, удаление заказа не уничтожает книгу. Связь M:N книга—автор
вынесена в отдельную таблицу.

## Шаг 3. Третья нормальная форма (3НФ)

**Правило:** 2НФ + нет транзитивных зависимостей — неключевой атрибут не должен зависеть
от другого неключевого атрибута.

Транзитивные зависимости, найденные в таблицах 2НФ:

| Таблица | Транзитивная зависимость | Решение |
|---|---|---|
| orders | `order_id → email → first_name, last_name, phone` (данные определяются покупателем, а не заказом) | выносим **customers**, в orders остаётся `customer_id` FK |
| orders | `order_id → (customer, адрес) → city, street, house, postal_code` | выносим **addresses** (у покупателя может быть несколько адресов), в orders — `address_id` FK |
| orders | `order_id → payment → pay_method, pay_status, paid_at, amount` (оплата — отдельное событие со своим жизненным циклом: pending → completed → refunded) | выносим **payments** со связью 1:0..1 |
| books | `book_id → publisher_name → publisher_country, website` | выносим **publishers**, в books — `publisher_id` FK |
| books | `book_id → category_name → parent_category` | выносим **categories** с рекурсивной ссылкой `parent_category_id`, в books — `category_id` FK |

Дополнительно появилась сущность **reviews** (отзывы) — её атрибуты (`rating`, `comment`)
зависят от пары (книга, покупатель), поэтому это отдельная таблица с `UNIQUE(book_id, customer_id)`.

### Итоговая модель в 3НФ (11 таблиц)

```
customers(customer_id PK, first_name, last_name, email UQ, phone UQ, birth_date, registered_at)
addresses(address_id PK, customer_id FK, city, street, house, apartment, postal_code, is_default)
categories(category_id PK, name UQ, parent_category_id FK → categories)
publishers(publisher_id PK, name UQ, country, website)
authors(author_id PK, first_name, last_name, birth_year, country)
books(book_id PK, isbn UQ, title, category_id FK, publisher_id FK, publish_year, pages, price, stock_quantity)
book_authors(book_id FK, author_id FK, author_order;  PK(book_id, author_id))
orders(order_id PK, customer_id FK, address_id FK, order_date, status)
order_items(order_id FK, book_id FK, quantity, unit_price, discount;  PK(order_id, book_id))
payments(payment_id PK, order_id FK UQ, amount, method, status, paid_at)
reviews(review_id PK, book_id FK, customer_id FK, rating, comment, created_at;  UQ(book_id, customer_id))
```

### Проверка «спорных» атрибутов

* **`order_items.unit_price` vs `books.price`.** Это не дублирование. `books.price` — текущая
  цена, которая меняется; `unit_price` — цена, по которой книга была продана в конкретном заказе.
  Она функционально зависит от ключа (`order_id`, `book_id`), а не от `book_id`, поэтому
  транзитивной зависимости нет. Без этого поля после изменения цены «поплыли» бы все старые чеки.
* **`payments.amount`.** Сумма, фактически списанная платёжной системой, — самостоятельный факт
  (может отличаться от суммы позиций при частичном возврате), поэтому хранится.
* **Сумма заказа, рейтинг книги, количество заказов клиента** — вычисляемые значения,
  в таблицах **не хранятся**, считаются запросами (см. CTE и оконные функции).
* **`addresses.city`** не выносится в отдельный справочник городов: в рамках задачи город —
  атомарное значение без собственных атрибутов, а вынос усложнил бы модель без выгоды
  (это допустимое проектное решение, модель остаётся в 3НФ).

**Итог:** каждая таблица описывает одну сущность или одну связь, каждый неключевой атрибут
зависит от ключа, от всего ключа и ни от чего, кроме ключа — модель находится в 3НФ.
