CREATE DATABASE CUSTOMERS_TRANSACTIONS;
UPDATE customers SET Gender = NULL WHERE Gender ='';
UPDATE customers SET Age = NULL WHERE Age ='';
ALTER TABLE customers MODIFY Age INT NULL;

SELECT * FROM customers;
SELECT * FROM Transactions;

CREATE TABLE Transactions
	(date_new DATE,
    Id_check INT,
    ID_client INT,
    Count_products DECIMAL(10,3), 
    Sum_payment DECIMAL(10,2));
    
    LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\TRANSACTIONS_final.csv"
    INTO TABLE transactions
    FIELDS TERMINATED BY ','
    LINES TERMINATED BY '\n'
    IGNORE 1 ROWS;
    
    SHOW VARIABLES LIKE 'secure_file_priv';
    
    # 1.список клиентов с непрерывной историей за год, то есть каждый месяц на регулярной основе 
    #без пропусков за указанный годовой период, средний чек за период с 01.06.2015 по 01.06.2016, 
    #средняя сумма покупок за месяц, количество всех операций по клиенту за период;
-- Подготовка: берем транзакции строго за период [2015-06-01, 2016-06-01)
WITH tx AS (
  SELECT
    ID_client,
    date_new,
    Sum_payment,
    DATE_FORMAT(date_new, '%Y-%m') AS ym
  FROM transactions
  WHERE date_new >= '2015-06-01'
    AND date_new <  '2016-06-01'
),

# всего операций, сумма, средний чек и сколько разных месяцев с транзакциями (клиента)
per_client AS (
  SELECT
    ID_client,
    COUNT(*)                     AS total_ops,
    SUM(Sum_payment)             AS total_sum,
    AVG(Sum_payment)             AS avg_check,
    COUNT(DISTINCT ym)           AS months_with_tx
  FROM tx
  GROUP BY ID_client
)
# Только те, у кого 12 разных месяцев с транзакциями (нет пропусков)
SELECT
  c.Id_client,
  c.Gender,
  c.Age,
  pc.total_ops,
  ROUND(pc.avg_check, 2)           AS avg_check_per_transaction,
  ROUND(pc.total_sum / 12, 2)      AS avg_spend_per_month,
  ROUND(pc.total_sum, 2)           AS total_sum_for_period
FROM per_client pc
JOIN customers c
  ON c.Id_client = pc.ID_client
WHERE pc.months_with_tx = 12
ORDER BY pc.total_sum DESC;

#2. информацию в разрезе месяцев:
#средняя сумма чека в месяц;
#среднее количество операций в месяц;
#среднее количество клиентов, которые совершали операции;
#долю от общего количества операций за год и долю в месяц от общей суммы операций;
#вывести % соотношение M/F/NA в каждом месяце с их долей затрат;

SELECT
    DATE_FORMAT(t.date_new, '%Y-%m') AS month,
    AVG(t.Sum_payment) AS avg_check, # средняя сумма чека
    COUNT(*) AS ops_in_month, # количество операций в месяце
    COUNT(DISTINCT t.ID_client) AS clients_in_month,  # число уникальных клиентов
    COUNT(*) / (SELECT COUNT(*) FROM transactions # доля месяца от общего количества операций
                WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01') * 100
        AS pct_ops_of_year,

    SUM(t.Sum_payment) / #доли
        (SELECT SUM(Sum_payment) FROM transactions 
         WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01') * 100
        AS pct_sum_of_year,
    SUM(CASE WHEN c.Gender='M'  THEN t.Sum_payment END) AS sum_M,
    SUM(CASE WHEN c.Gender='F'  THEN t.Sum_payment END) AS sum_F,
    SUM(CASE WHEN c.Gender IS NULL OR c.Gender NOT IN ('M','F')
             THEN t.Sum_payment END) AS sum_NA,

    COUNT(DISTINCT CASE WHEN c.Gender='M' THEN t.ID_client END) /
        COUNT(DISTINCT t.ID_client) * 100 AS pct_clients_M,

    COUNT(DISTINCT CASE WHEN c.Gender='F' THEN t.ID_client END) /
        COUNT(DISTINCT t.ID_client) * 100 AS pct_clients_F,

    COUNT(DISTINCT CASE WHEN c.Gender NOT IN ('M','F') OR c.Gender IS NULL
         THEN t.ID_client END) /
        COUNT(DISTINCT t.ID_client) * 100 AS pct_clients_NA

FROM transactions t
LEFT JOIN customers c
       ON c.Id_client = t.ID_client
WHERE t.date_new >= '2015-06-01'
  AND t.date_new <  '2016-06-01'
GROUP BY month
ORDER BY month;

#3. возрастные группы клиентов с шагом 10 лет и отдельно клиентов, у которых нет данной информации, 
#с параметрами сумма и количество операций за весь период, и поквартально - средние показатели и %.

WITH tx AS (
    SELECT 
        t.ID_client,
        t.Sum_payment,
        t.date_new,
        c.Age,
        CASE
            WHEN c.Age IS NULL THEN 'NA'
            ELSE CONCAT(FLOOR(c.Age/10)*10, '-', FLOOR(c.Age/10)*10 + 9)
        END AS age_group
    FROM transactions t
    LEFT JOIN customers c ON c.Id_client = t.ID_client
    WHERE t.date_new >= '2015-06-01' 
      AND t.date_new <  '2016-06-01'
),

tx_quarter AS (
    SELECT                                                          # Поквартальная группировка
        age_group,
        CONCAT(YEAR(date_new), '-Q', QUARTER(date_new)) AS quarter,
        SUM(Sum_payment) AS quarter_sum,
        COUNT(*) AS quarter_ops
    FROM tx
    GROUP BY age_group, quarter
),

tx_total AS (
    SELECT                                         # Итоги по возрастной группе за весь год
        age_group,
        SUM(Sum_payment) AS total_sum_year,
        COUNT(*) AS total_ops_year
    FROM tx
    GROUP BY age_group
),

year_totals AS (
    SELECT                                            # Годовые общие суммы для долей
        SUM(Sum_payment) AS all_sum_year,
        COUNT(*) AS all_ops_year
    FROM tx
)
SELECT
    q.age_group,
    q.quarter,
    q.quarter_sum AS sum_quarter, 
    q.quarter_ops AS ops_quarter,
    ROUND(q.quarter_sum / q.quarter_ops, 2) AS avg_check_quarter,
    ROUND(q.quarter_sum / y.all_sum_year * 100, 2) AS pct_sum_of_year,
    
    t.total_sum_year, # годовые итоги группы
    t.total_ops_year

FROM tx_quarter q
JOIN tx_total t  ON t.age_group = q.age_group
JOIN year_totals y
ORDER BY age_group, quarter;

