-- Hospital Training DB: final assignment solutions (SQL Server / T-SQL)

USE HospitalTrainingDB;


-- Q1. Patients who visited more than one doctor
-- With the sample data this returns no rows: every patient sees one doctor only.
SELECT
    p.PatientID,
    p.FirstName,
    p.LastName,
    COUNT(DISTINCT a.DoctorID) AS DoctorsVisited
FROM Patients p
JOIN Appointments a ON a.PatientID = p.PatientID
GROUP BY p.PatientID, p.FirstName, p.LastName
HAVING COUNT(DISTINCT a.DoctorID) > 1;


-- Q2. Doctor with the highest average treatment cost
SELECT TOP 1
    d.DoctorID,
    d.FirstName,
    d.LastName,
    AVG(t.Cost) AS AvgTreatmentCost
FROM Doctors d
JOIN Appointments a ON a.DoctorID = d.DoctorID
JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
GROUP BY d.DoctorID, d.FirstName, d.LastName
ORDER BY AvgTreatmentCost DESC;


-- Q3. Patients whose total treatment cost is above the average patient total
SELECT
    p.PatientID,
    p.FirstName,
    p.LastName,
    SUM(t.Cost) AS TotalCost
FROM Patients p
JOIN Appointments a ON a.PatientID = p.PatientID
JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
GROUP BY p.PatientID, p.FirstName, p.LastName
HAVING SUM(t.Cost) > (
    SELECT AVG(x.Total)
    FROM (
        SELECT SUM(t2.Cost) AS Total
        FROM Appointments a2
        JOIN Treatments t2 ON t2.AppointmentID = a2.AppointmentID
        GROUP BY a2.PatientID
    ) x
)
ORDER BY TotalCost DESC;


-- Q4. Doctors with more appointments than the average doctor
SELECT
    d.DoctorID,
    d.FirstName,
    d.LastName,
    COUNT(a.AppointmentID) AS AppointmentCount
FROM Doctors d
JOIN Appointments a ON a.DoctorID = d.DoctorID
GROUP BY d.DoctorID, d.FirstName, d.LastName
HAVING COUNT(a.AppointmentID) > (
    SELECT AVG(CAST(x.Cnt AS DECIMAL(10,2)))
    FROM (
        SELECT COUNT(*) AS Cnt
        FROM Appointments
        GROUP BY DoctorID
    ) x
);


-- Q5. Monthly appointment counts and the busiest month
-- WITH TIES is used because January and February both have 4 appointments
-- in the sample data. Plain TOP 1 would pick one of them arbitrarily.
WITH MonthlyAppointments AS (
    SELECT
        YEAR(AppointmentDate)  AS ApptYear,
        MONTH(AppointmentDate) AS ApptMonth,
        COUNT(*)               AS AppointmentCount
    FROM Appointments
    GROUP BY YEAR(AppointmentDate), MONTH(AppointmentDate)
)
SELECT TOP 1 WITH TIES
    ApptYear,
    ApptMonth,
    AppointmentCount
FROM MonthlyAppointments
ORDER BY AppointmentCount DESC;


-- Q6. Each treatment next to the patient's average treatment cost (no GROUP BY)
SELECT
    a.PatientID,
    t.TreatmentID,
    t.TreatmentName,
    t.Cost,
    AVG(t.Cost) OVER (PARTITION BY a.PatientID) AS PatientAvgCost
FROM Treatments t
JOIN Appointments a ON a.AppointmentID = t.AppointmentID
ORDER BY a.PatientID, t.TreatmentID;


-- Q7. Previous appointment date for each patient
SELECT
    p.PatientID,
    p.FirstName,
    p.LastName,
    a.AppointmentID,
    a.AppointmentDate,
    LAG(a.AppointmentDate) OVER (
        PARTITION BY p.PatientID
        ORDER BY a.AppointmentDate
    ) AS PreviousAppointmentDate
FROM Patients p
JOIN Appointments a ON a.PatientID = p.PatientID
ORDER BY p.PatientID, a.AppointmentDate;


-- Q8. Next appointment date for each patient
SELECT
    p.PatientID,
    p.FirstName,
    p.LastName,
    a.AppointmentID,
    a.AppointmentDate,
    LEAD(a.AppointmentDate) OVER (
        PARTITION BY p.PatientID
        ORDER BY a.AppointmentDate
    ) AS NextAppointmentDate
FROM Patients p
JOIN Appointments a ON a.PatientID = p.PatientID
ORDER BY p.PatientID, a.AppointmentDate;


-- Q9. First appointment for every patient
WITH Ranked AS (
    SELECT
        a.PatientID,
        a.AppointmentID,
        a.AppointmentDate,
        a.DoctorID,
        ROW_NUMBER() OVER (
            PARTITION BY a.PatientID
            ORDER BY a.AppointmentDate
        ) AS RowNum
    FROM Appointments a
)
SELECT
    p.PatientID,
    p.FirstName,
    p.LastName,
    r.AppointmentID,
    r.AppointmentDate,
    r.DoctorID
FROM Ranked r
JOIN Patients p ON p.PatientID = r.PatientID
WHERE r.RowNum = 1
ORDER BY p.PatientID;


-- Q10. Each patient's share of total treatment revenue
WITH PatientSpending AS (
    SELECT
        p.PatientID,
        p.FirstName,
        p.LastName,
        COALESCE(SUM(t.Cost), 0) AS TotalSpending
    FROM Patients p
    LEFT JOIN Appointments a ON a.PatientID = p.PatientID
    LEFT JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
    GROUP BY p.PatientID, p.FirstName, p.LastName
)
SELECT
    PatientID,
    FirstName,
    LastName,
    TotalSpending,
    CAST(100.0 * TotalSpending / NULLIF(SUM(TotalSpending) OVER (), 0) AS DECIMAL(5,2)) AS PctOfRevenue
FROM PatientSpending
ORDER BY TotalSpending DESC;


-- Q11. Patient spending leaderboard
WITH PatientSpending AS (
    SELECT
        p.PatientID,
        p.FirstName + ' ' + p.LastName AS PatientName,
        COALESCE(SUM(t.Cost), 0)       AS TotalSpending
    FROM Patients p
    LEFT JOIN Appointments a ON a.PatientID = p.PatientID
    LEFT JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
    GROUP BY p.PatientID, p.FirstName, p.LastName
)
SELECT
    DENSE_RANK() OVER (ORDER BY TotalSpending DESC) AS SpendingRank,
    PatientName,
    TotalSpending,
    CAST(100.0 * TotalSpending / NULLIF(SUM(TotalSpending) OVER (), 0) AS DECIMAL(5,2)) AS PctOfTotalRevenue
FROM PatientSpending
ORDER BY SpendingRank, PatientName;


-- Q12. Loyal patients: at least 3 visits and spending above the average patient
WITH PatientStats AS (
    SELECT
        p.PatientID,
        p.FirstName,
        p.LastName,
        COUNT(DISTINCT a.AppointmentID) AS Visits,
        COALESCE(SUM(t.Cost), 0)        AS TotalSpending
    FROM Patients p
    LEFT JOIN Appointments a ON a.PatientID = p.PatientID
    LEFT JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
    GROUP BY p.PatientID, p.FirstName, p.LastName
)
SELECT
    PatientID,
    FirstName,
    LastName,
    Visits,
    TotalSpending
FROM PatientStats
WHERE Visits >= 3
  AND TotalSpending > (SELECT AVG(TotalSpending) FROM PatientStats);


-- Q13. Doctor report: patients, appointments, revenue, revenue rank
-- Appointments and revenue are calculated in separate CTEs so that joining
-- to Treatments doesn't inflate the appointment count.
WITH ApptStats AS (
    SELECT
        DoctorID,
        COUNT(DISTINCT PatientID) AS NumPatients,
        COUNT(AppointmentID)      AS NumAppointments
    FROM Appointments
    GROUP BY DoctorID
),
RevenueStats AS (
    SELECT
        a.DoctorID,
        SUM(t.Cost) AS Revenue
    FROM Appointments a
    JOIN Treatments t ON t.AppointmentID = a.AppointmentID
    GROUP BY a.DoctorID
)
SELECT
    d.FirstName + ' ' + d.LastName AS Doctor,
    COALESCE(s.NumPatients, 0)     AS NumberOfPatients,
    COALESCE(s.NumAppointments, 0) AS NumberOfAppointments,
    COALESCE(r.Revenue, 0)         AS RevenueGenerated,
    DENSE_RANK() OVER (ORDER BY COALESCE(r.Revenue, 0) DESC) AS RevenueRank
FROM Doctors d
LEFT JOIN ApptStats s    ON s.DoctorID = d.DoctorID
LEFT JOIN RevenueStats r ON r.DoctorID = d.DoctorID
ORDER BY RevenueRank, Doctor;


-- Q14. Top doctor by revenue in each department
WITH DoctorRevenue AS (
    SELECT
        d.DoctorID,
        d.FirstName + ' ' + d.LastName AS DoctorName,
        d.DepartmentID,
        COALESCE(SUM(t.Cost), 0)       AS Revenue
    FROM Doctors d
    LEFT JOIN Appointments a ON a.DoctorID = d.DoctorID
    LEFT JOIN Treatments t   ON t.AppointmentID = a.AppointmentID
    GROUP BY d.DoctorID, d.FirstName, d.LastName, d.DepartmentID
),
Ranked AS (
    SELECT
        DoctorName,
        DepartmentID,
        Revenue,
        ROW_NUMBER() OVER (
            PARTITION BY DepartmentID
            ORDER BY Revenue DESC
        ) AS RowNum
    FROM DoctorRevenue
)
SELECT
    dep.DepartmentName,
    r.DoctorName AS TopDoctor,
    r.Revenue
FROM Ranked r
JOIN Departments dep ON dep.DepartmentID = r.DepartmentID
WHERE r.RowNum = 1
ORDER BY dep.DepartmentName;


-- Q15. Patient lifetime value
-- Each measure gets its own CTE, otherwise the joins multiply rows
-- and the counts and sums come out wrong.
WITH Visits AS (
    SELECT PatientID, COUNT(AppointmentID) AS TotalVisits
    FROM Appointments
    GROUP BY PatientID
),
TreatmentStats AS (
    SELECT
        a.PatientID,
        COUNT(t.TreatmentID) AS TotalTreatments,
        SUM(t.Cost)          AS TotalSpending
    FROM Appointments a
    JOIN Treatments t ON t.AppointmentID = a.AppointmentID
    GROUP BY a.PatientID
),
PrescriptionStats AS (
    SELECT
        a.PatientID,
        COUNT(pr.PrescriptionID) AS TotalPrescriptions
    FROM Appointments a
    JOIN Prescriptions pr ON pr.AppointmentID = a.AppointmentID
    GROUP BY a.PatientID
)
SELECT
    p.PatientID,
    p.FirstName + ' ' + p.LastName       AS PatientName,
    COALESCE(v.TotalVisits, 0)           AS TotalVisits,
    COALESCE(ts.TotalTreatments, 0)      AS TotalTreatments,
    COALESCE(ps.TotalPrescriptions, 0)   AS TotalPrescriptions,
    COALESCE(ts.TotalSpending, 0)        AS TotalSpending
FROM Patients p
LEFT JOIN Visits v             ON v.PatientID = p.PatientID
LEFT JOIN TreatmentStats ts    ON ts.PatientID = p.PatientID
LEFT JOIN PrescriptionStats ps ON ps.PatientID = p.PatientID
ORDER BY TotalSpending DESC;


-- Q16. Executive dashboard
SELECT
    (SELECT COUNT(*) FROM Patients)     AS TotalPatients,
    (SELECT COUNT(*) FROM Doctors)      AS TotalDoctors,
    (SELECT COUNT(*) FROM Appointments) AS TotalAppointments,
    (SELECT COUNT(*) FROM Treatments)   AS TotalTreatments,
    (SELECT COALESCE(SUM(Cost), 0) FROM Treatments) AS TotalRevenue,
    (SELECT COALESCE(SUM(Cost), 0) FROM Treatments)
        / NULLIF((SELECT COUNT(*) FROM Patients), 0) AS AvgRevenuePerPatient;
