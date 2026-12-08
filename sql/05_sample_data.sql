-- =====================================================================
-- CS 341 | Multi-Sport Tournament Management System
-- 05_sample_data.sql : simulated sample data                 Owner: A
--
-- Rules this file follows (PROJECT_GUIDE.md section 3, Step 4):
--  * All data is invented.
--  * Dates are relative to CURRENT_DATE, so there are always past results
--    and future fixtures, whatever day the demo happens.
--  * Scores match sport.score_unit, and a side's player stats never add up
--    to more than its score.
--  * Registrations, fixtures and results go through the procedures, never
--    raw INSERTs, so loading this file already exercises every trigger.
--  * The database is rebuilt from scratch each time, so IDs are fixed.
--    They are written in the comments; CALL arguments must be literals.
--
-- What it contains
--   Tournament                                   Discipline      Format       State
--   1 Karachi Premier Football League 2026      Football        round robin  ongoing   (4 of 6 played)
--   2 Sindh T20 Cup 2026                         Cricket         round robin  completed
--   3 IBA Inter-Club Basketball Cup              Basketball      round robin  ongoing   (1 of 3 played)
--   4 IBA Open 2026 - Men's Singles              Tennis Singles  knockout     ongoing   (QF + SF played, final to come)
--   5 IBA Doubles Round Robin 2026               Tennis Doubles  round robin  ongoing   (3 pairs: too few for a knockout, Q9)
--   6 Inter-University Tennis Team Championship  Tennis Team     round robin  ongoing   (4 of 6 ties played)
--   7 IBA Open 2026 - Women's Singles            Tennis Singles  knockout     upcoming  (4 entries, draw not made yet)
-- =====================================================================


-- ---------------------------------------------------------------------
-- Disciplines (sport_id 1-6)
-- ---------------------------------------------------------------------
INSERT INTO sport (name, max_roster, points_win, points_draw, points_loss,
                   allows_draw, match_duration_minutes, score_unit) VALUES
('Football',       20, 3, 1, 0, TRUE,  120, 'goals'),     -- 1
('Cricket',        15, 2, 1, 0, TRUE,  210, 'runs'),      -- 2  T20: about 3.5 h
('Basketball',     12, 2, 0, 0, FALSE, 120, 'points'),    -- 3
('Tennis Singles',  1, 2, 0, 0, FALSE,  90, 'sets'),      -- 4  Q8: entry = one player
('Tennis Doubles',  2, 2, 0, 0, FALSE,  90, 'sets'),      -- 5  Q8, Q12: entry = the pair
('Tennis Team',     6, 2, 0, 0, FALSE, 180, 'rubbers');   -- 6  Q8, Q2: entry = university squad


-- ---------------------------------------------------------------------
-- Venues (venue_id 1-6)
-- ---------------------------------------------------------------------
INSERT INTO venue (name, city, capacity, courts, surface) VALUES
('National Stadium',     'Karachi', 34000, 1, 'grass'),       -- 1
('KMC Football Stadium', 'Karachi', 10000, 1, 'grass'),       -- 2
('IBA Sports Complex',   'Karachi',  2500, 2, 'hard'),        -- 3
('Karsaz Indoor Arena',  'Karachi',  1500, 2, 'hard'),        -- 4
('IBA Tennis Courts',    'Karachi',   300, 4, 'synthetic'),   -- 5  Q13
('City Clay Courts',     'Karachi',   200, 3, 'clay');        -- 6  Q13


-- ---------------------------------------------------------------------
-- Entries (team_id 1-29)
-- ---------------------------------------------------------------------
INSERT INTO team (sport_id, name, city, manager_name, manager_email) VALUES
-- Football 1-4
(1, 'Karachi Strikers', 'Karachi', 'Ahsan Raza',     'ahsan@strikers.pk'),          -- 1
(1, 'Lyari Lions',      'Karachi', 'Bilal Shah',     'bilal@lyarilions.pk'),        -- 2
(1, 'Clifton United',   'Karachi', 'Sara Malik',     'sara@cliftonunited.pk'),      -- 3
(1, 'Defence FC',       'Karachi', 'Omar Farooq',    'omar@defencefc.pk'),          -- 4
-- Cricket 5-7
(2, 'Sindh Warriors',   'Karachi', 'Hamza Ali',      'hamza@sindhwarriors.pk'),     -- 5
(2, 'Port City Kings',  'Karachi', 'Imran Qureshi',  'imran@portcitykings.pk'),     -- 6
(2, 'Seaview Riders',   'Karachi', 'Zainab Khan',    'zainab@seaviewriders.pk'),    -- 7
-- Basketball 8-10
(3, 'IBA Hoopers',      'Karachi', 'Daniyal Sheikh', 'daniyal@ibahoopers.pk'),      -- 8
(3, 'Gulshan Giants',   'Karachi', 'Faizan Ahmed',   'faizan@gulshangiants.pk'),    -- 9
(3, 'Saddar Slammers',  'Karachi', 'Hira Noor',      'hira@saddarslammers.pk'),     -- 10
-- Tennis singles, men 11-18: the entry is the player, who is also the contact
(4, 'Hamza Rauf',       'Karachi', 'Hamza Rauf',     'hamza.rauf@mail.pk'),         -- 11
(4, 'Ali Haider',       'Karachi', 'Ali Haider',     'ali.haider@mail.pk'),         -- 12
(4, 'Saad Mirza',       'Karachi', 'Saad Mirza',     'saad.mirza@mail.pk'),         -- 13
(4, 'Usman Khalid',     'Karachi', 'Usman Khalid',   'usman.khalid@mail.pk'),       -- 14
(4, 'Bilal Ahmed',      'Karachi', 'Bilal Ahmed',    'bilal.ahmed@mail.pk'),        -- 15
(4, 'Zain Siddiqui',    'Karachi', 'Zain Siddiqui',  'zain.siddiqui@mail.pk'),      -- 16
(4, 'Faraz Hussain',    'Karachi', 'Faraz Hussain',  'faraz.hussain@mail.pk'),      -- 17
(4, 'Omer Javed',       'Karachi', 'Omer Javed',     'omer.javed@mail.pk'),         -- 18
-- Tennis doubles 19-21: pairs the players formed themselves (Q12)
(5, 'Ahmed / Bukhari',  'Karachi', 'Talal Ahmed',    'talal.ahmed@mail.pk'),        -- 19
(5, 'Lodhi / Qureshi',  'Karachi', 'Musa Lodhi',     'musa.lodhi@mail.pk'),         -- 20
(5, 'Rana / Siddiq',    'Lahore',  'Fahim Rana',     'fahim.rana@mail.pk'),         -- 21
-- Tennis team 22-25: university squads (Q2)
(6, 'IBA Karachi',      'Karachi', 'Kamran Saleem',  'tennis@iba-sports.pk'),       -- 22
(6, 'NED University',   'Karachi', 'Asad Mehmood',   'tennis@ned-sports.pk'),       -- 23
(6, 'Habib University', 'Karachi', 'Nida Farhan',    'tennis@habib-sports.pk'),     -- 24
(6, 'FAST Karachi',     'Karachi', 'Rashid Latif',   'tennis@fast-sports.pk'),      -- 25
-- Tennis singles, women 26-29
(4, 'Ayesha Kamran',    'Karachi', 'Ayesha Kamran',  'ayesha.kamran@mail.pk'),      -- 26
(4, 'Mahnoor Tariq',    'Karachi', 'Mahnoor Tariq',  'mahnoor.tariq@mail.pk'),      -- 27
(4, 'Sana Iqbal',       'Lahore',  'Sana Iqbal',     'sana.iqbal@mail.pk'),         -- 28
(4, 'Zoya Hassan',      'Karachi', 'Zoya Hassan',    'zoya.hassan@mail.pk');        -- 29


-- ---------------------------------------------------------------------
-- Players. Every player name is unique, so stats below can look players up
-- by name. Squads are below max_roster, except the tennis entries, which
-- are exactly full (1 or 2), and FAST Karachi, which has 5 of 6 so the demo
-- can add a 6th and then see a 7th rejected.
-- ---------------------------------------------------------------------
INSERT INTO player (team_id, name, dob, position, jersey_no) VALUES
-- 1 Karachi Strikers
(1, 'Usman Tariq',    '2000-03-14', 'Forward',    9),
(1, 'Kamran Baig',    '1998-07-21', 'Midfielder', 8),
(1, 'Adeel Hussain',  '1999-11-02', 'Goalkeeper', 1),
(1, 'Faisal Karim',   '2001-05-19', 'Defender',   5),
(1, 'Nadeem Abbas',   '1997-08-30', 'Defender',   4),
(1, 'Waleed Anjum',   '2002-01-07', 'Midfielder', 10),
(1, 'Hasnain Raza',   '2000-12-12', 'Forward',    11),
-- 2 Lyari Lions
(2, 'Rizwan Lashari', '2001-01-30', 'Forward',    10),
(2, 'Saad Baloch',    '1997-05-18', 'Defender',   4),
(2, 'Tahir Jamil',    '2000-09-09', 'Goalkeeper', 1),
(2, 'Jawad Brohi',    '1999-04-04', 'Midfielder', 8),
(2, 'Arsalan Khoso',  '2002-10-21', 'Defender',   5),
(2, 'Nabeel Jatoi',   '2001-06-15', 'Forward',    9),
(2, 'Sohail Magsi',   '1998-02-27', 'Midfielder', 6),
-- 3 Clifton United
(3, 'Noman Siddiqui', '1999-02-25', 'Forward',    11),
(3, 'Waqar Iqbal',    '2002-06-12', 'Midfielder', 6),
(3, 'Raheel Ansari',  '1998-09-03', 'Goalkeeper', 1),
(3, 'Danish Kazmi',   '2000-07-17', 'Defender',   2),
(3, 'Ammar Rizvi',    '2001-03-22', 'Defender',   5),
(3, 'Sameer Naqvi',   '1999-12-01', 'Midfielder', 8),
(3, 'Haris Zaidi',    '2003-05-09', 'Forward',    9),
-- 4 Defence FC
(4, 'Fahad Mirza',    '1998-12-05', 'Forward',    7),
(4, 'Yasir Qazi',     '2001-08-27', 'Defender',   3),
(4, 'Mohsin Abbasi',  '1997-11-14', 'Goalkeeper', 1),
(4, 'Taimoor Shah',   '2000-04-28', 'Defender',   4),
(4, 'Uzair Malik',    '2002-09-19', 'Midfielder', 8),
(4, 'Zeeshan Haq',    '1999-01-11', 'Midfielder', 10),
(4, 'Rafay Butt',     '2001-10-02', 'Forward',    9),
-- 5 Sindh Warriors
(5, 'Babar Hashmi',   '1996-10-10', 'Batsman',      56),
(5, 'Shahid Memon',   '1995-04-03', 'Bowler',       12),
(5, 'Arif Soomro',    '1998-06-24', 'Batsman',      7),
(5, 'Imtiaz Channa',  '1997-02-13', 'All-rounder',  22),
(5, 'Majid Pirzada',  '1999-08-08', 'Wicketkeeper', 33),
(5, 'Naveed Shaikh',  '2000-11-29', 'Bowler',       44),
(5, 'Qasim Larik',    '2001-03-16', 'Bowler',       91),
-- 6 Port City Kings
(6, 'Junaid Rao',     '1997-07-07', 'All-rounder',  23),
(6, 'Asif Dar',       '1999-01-19', 'Bowler',       45),
(6, 'Kashan Mirza',   '1998-05-05', 'Batsman',      14),
(6, 'Owais Ghani',    '2000-02-20', 'Batsman',      17),
(6, 'Saqib Lodhi',    '1996-12-30', 'Wicketkeeper', 27),
(6, 'Wasif Naqvi',    '2001-07-23', 'Bowler',       61),
(6, 'Ehtisham Khan',  '1999-09-12', 'Bowler',       88),
-- 7 Seaview Riders
(7, 'Kashif Anwar',   '2000-05-22', 'Batsman',      18),
(7, 'Rehan Gul',      '1998-03-30', 'Wicketkeeper', 77),
(7, 'Zubair Hingoro', '1997-10-06', 'Batsman',      3),
(7, 'Adnan Shar',     '1999-06-18', 'All-rounder',  21),
(7, 'Moiz Kalhoro',   '2001-01-25', 'Bowler',       31),
(7, 'Salman Tunio',   '2000-08-14', 'Bowler',       66),
(7, 'Fawad Jamali',   '1998-11-03', 'Batsman',      9),
-- 8 IBA Hoopers
(8, 'Ali Zafar',      '2002-02-14', 'Guard',   3),
(8, 'Hassan Javed',   '2001-09-23', 'Center',  15),
(8, 'Mustafa Ilyas',  '2003-04-01', 'Forward', 7),
(8, 'Daud Hamid',     '2002-12-19', 'Guard',   11),
(8, 'Ahad Nisar',     '2001-06-06', 'Forward', 23),
(8, 'Bilawal Saeed',  '2000-10-10', 'Center',  32),
-- 9 Gulshan Giants
(9, 'Murtaza Khan',   '2000-11-11', 'Forward', 8),
(9, 'Shayan Butt',    '2003-04-16', 'Guard',   5),
(9, 'Rohail Asghar',  '2001-02-02', 'Center',  12),
(9, 'Umer Farid',     '2002-07-27', 'Guard',   4),
(9, 'Saim Latif',     '1999-05-31', 'Forward', 20),
(9, 'Hammad Tahir',   '2000-09-15', 'Forward', 33),
-- 10 Saddar Slammers
(10, 'Talha Mansoor', '1999-06-06', 'Center',  21),
(10, 'Owais Rehman',  '2001-12-01', 'Forward', 14),
(10, 'Ibrahim Junejo','2002-03-03', 'Guard',   2),
(10, 'Kaleem Akbar',  '2000-01-20', 'Guard',   6),
(10, 'Sufyan Rauf',   '2001-08-08', 'Forward', 10),
(10, 'Areeb Kamal',   '2003-10-30', 'Center',  34);

-- Tennis players: no jersey numbers; ranking drives seeding (Q11)
INSERT INTO player (team_id, name, dob, position, ranking) VALUES
-- Men's singles 11-18
(11, 'Hamza Rauf',       '2001-04-12', 'Singles', 5),
(12, 'Ali Haider',       '2000-09-30', 'Singles', 2),
(13, 'Saad Mirza',       '2002-01-18', 'Singles', 11),
(14, 'Usman Khalid',     '1999-06-05', 'Singles', 1),
(15, 'Bilal Ahmed',      '2003-02-22', 'Singles', 8),
(16, 'Zain Siddiqui',    '2001-11-09', 'Singles', 3),
(17, 'Faraz Hussain',    '2002-07-14', 'Singles', NULL),   -- unranked, so seeded last
(18, 'Omer Javed',       '2000-03-27', 'Singles', 14),
-- Doubles pairs 19-21 (exactly 2 each)
(19, 'Talal Ahmed',      '2000-08-21', 'Doubles', 6),
(19, 'Shehryar Bukhari', '2001-01-09', 'Doubles', 9),
(20, 'Musa Lodhi',       '1999-03-17', 'Doubles', 4),
(20, 'Hamid Qureshi',    '2002-05-28', 'Doubles', 12),
(21, 'Fahim Rana',       '2000-12-24', 'Doubles', NULL),
(21, 'Junaid Siddiq',    '2001-10-13', 'Doubles', 15),
-- 22 IBA Karachi (6)
(22, 'Hasan Abidi',      '2003-01-15', 'Singles', 20),
(22, 'Mikail Saeed',     '2004-04-02', 'Singles', 25),
(22, 'Yahya Baig',       '2003-09-09', 'Singles', 31),
(22, 'Rayyan Sheikh',    '2004-06-20', 'Doubles', NULL),
(22, 'Abdullah Noor',    '2002-11-11', 'Doubles', NULL),
(22, 'Shahzaib Ali',     '2003-07-07', 'Doubles', NULL),
-- 23 NED University (6)
(23, 'Areeb Hashmi',     '2002-02-18', 'Singles', 18),
(23, 'Taha Rizwan',      '2003-05-05', 'Singles', 27),
(23, 'Daniyal Akram',    '2004-01-30', 'Singles', NULL),
(23, 'Sarim Javed',      '2003-08-16', 'Doubles', NULL),
(23, 'Moeed Anwar',      '2002-12-03', 'Doubles', NULL),
(23, 'Huzaifa Khan',     '2004-03-25', 'Doubles', NULL),
-- 24 Habib University (6)
(24, 'Saif Ullah',       '2003-10-10', 'Singles', 22),
(24, 'Ahsan Zubair',     '2002-06-06', 'Singles', 35),
(24, 'Ali Raza Kazmi',   '2004-02-14', 'Singles', NULL),
(24, 'Hamza Irfan',      '2003-04-19', 'Doubles', NULL),
(24, 'Fahad Waqas',      '2002-09-27', 'Doubles', NULL),
(24, 'Mehdi Abbas',      '2004-07-01', 'Doubles', NULL),
-- 25 FAST Karachi (5 of 6: room for one more)
(25, 'Usama Tariq',      '2003-03-03', 'Singles', 30),
(25, 'Bilal Shakeel',    '2002-08-08', 'Singles', NULL),
(25, 'Zohaib Hassan',    '2004-05-12', 'Singles', NULL),
(25, 'Waleed Arif',      '2003-12-21', 'Doubles', NULL),
(25, 'Danish Ali',       '2002-10-05', 'Doubles', NULL),
-- Women's singles 26-29
(26, 'Ayesha Kamran',    '2002-05-14', 'Singles', 3),
(27, 'Mahnoor Tariq',    '2001-09-01', 'Singles', 1),
(28, 'Sana Iqbal',       '2003-02-11', 'Singles', 7),
(29, 'Zoya Hassan',      '2004-06-23', 'Singles', NULL);


-- ---------------------------------------------------------------------
-- Tournaments (tournament_id 1-7). All start as 'upcoming' (the default);
-- the procedures move them on.
-- ---------------------------------------------------------------------
INSERT INTO tournament (sport_id, name, start_date, end_date, format, sponsorship_budget, prize_money) VALUES
(1, 'Karachi Premier Football League 2026',      CURRENT_DATE - 15, CURRENT_DATE + 15, 'round_robin', 2000000, 500000),  -- 1
(2, 'Sindh T20 Cup 2026',                        CURRENT_DATE - 30, CURRENT_DATE - 10, 'round_robin', 3000000, 1000000), -- 2
(3, 'IBA Inter-Club Basketball Cup',             CURRENT_DATE - 5,  CURRENT_DATE + 10, 'round_robin',  800000, 200000),  -- 3
(4, 'IBA Open 2026 - Men''s Singles',            CURRENT_DATE - 5,  CURRENT_DATE + 5,  'knockout',     500000, 150000),  -- 4
(5, 'IBA Doubles Round Robin 2026',              CURRENT_DATE - 4,  CURRENT_DATE + 3,  'round_robin',  300000,  80000),  -- 5
(6, 'Inter-University Tennis Team Championship', CURRENT_DATE - 6,  CURRENT_DATE + 6,  'round_robin', 1200000, 300000),  -- 6
(4, 'IBA Open 2026 - Women''s Singles',          CURRENT_DATE + 3,  CURRENT_DATE + 8,  'knockout',     400000, 120000);  -- 7


-- ---------------------------------------------------------------------
-- Registrations (sp_register_team checks the discipline matches and the
-- tournament is still upcoming)
-- ---------------------------------------------------------------------
CALL sp_register_team(1, 1);  CALL sp_register_team(1, 2);  CALL sp_register_team(1, 3);  CALL sp_register_team(1, 4);
CALL sp_register_team(2, 5);  CALL sp_register_team(2, 6);  CALL sp_register_team(2, 7);
CALL sp_register_team(3, 8);  CALL sp_register_team(3, 9);  CALL sp_register_team(3, 10);
CALL sp_register_team(4, 11); CALL sp_register_team(4, 12); CALL sp_register_team(4, 13); CALL sp_register_team(4, 14);
CALL sp_register_team(4, 15); CALL sp_register_team(4, 16); CALL sp_register_team(4, 17); CALL sp_register_team(4, 18);
CALL sp_register_team(5, 19); CALL sp_register_team(5, 20); CALL sp_register_team(5, 21);
CALL sp_register_team(6, 22); CALL sp_register_team(6, 23); CALL sp_register_team(6, 24); CALL sp_register_team(6, 25);
CALL sp_register_team(7, 26); CALL sp_register_team(7, 27); CALL sp_register_team(7, 28); CALL sp_register_team(7, 29);


-- ---------------------------------------------------------------------
-- 1. Football league (round robin, KMC Football Stadium, 1 pitch)
--    6 fixtures = every pair once; 4 played, 2 to come
-- sp_schedule_match(tournament, venue, home, away, datetime, court, round)
-- ---------------------------------------------------------------------
CALL sp_schedule_match(1, 2, 1, 2, (CURRENT_DATE - 14) + TIME '18:00');   -- match 1
CALL sp_schedule_match(1, 2, 3, 4, (CURRENT_DATE - 13) + TIME '18:00');   -- match 2
CALL sp_schedule_match(1, 2, 1, 3, (CURRENT_DATE - 7)  + TIME '18:00');   -- match 3
CALL sp_schedule_match(1, 2, 2, 4, (CURRENT_DATE - 6)  + TIME '18:00');   -- match 4
CALL sp_schedule_match(1, 2, 1, 4, (CURRENT_DATE + 3)  + TIME '18:00');   -- match 5 (upcoming)
CALL sp_schedule_match(1, 2, 2, 3, (CURRENT_DATE + 4)  + TIME '18:00');   -- match 6 (upcoming)

CALL sp_record_result(1, 2, 1, 'Khalid Mehmood');   -- Strikers 2-1 Lions; tournament becomes ongoing
CALL sp_record_result(2, 1, 1, 'Asif Iqbal');       -- Clifton 1-1 Defence (football allows draws)
CALL sp_record_result(3, 0, 2, 'Khalid Mehmood');   -- Strikers 0-2 Clifton
CALL sp_record_result(4, 2, 0, 'Tariq Jameel');     -- Lions 2-0 Defence


-- ---------------------------------------------------------------------
-- 2. Cricket T20 cup (round robin, National Stadium) - finished
-- ---------------------------------------------------------------------
CALL sp_schedule_match(2, 1, 5, 6, (CURRENT_DATE - 25) + TIME '14:00');   -- match 7
CALL sp_schedule_match(2, 1, 6, 7, (CURRENT_DATE - 22) + TIME '14:00');   -- match 8
CALL sp_schedule_match(2, 1, 5, 7, (CURRENT_DATE - 18) + TIME '14:00');   -- match 9

CALL sp_record_result(7, 165, 142, 'Aleem Dar');      -- Warriors won by 23 runs
CALL sp_record_result(8, 160, 178, 'Ahsan Raza');     -- Riders won by 18 runs
CALL sp_record_result(9, 130, 134, 'Aleem Dar');      -- Riders won by 4 runs
CALL sp_complete_tournament(2);                       -- nothing left to play


-- ---------------------------------------------------------------------
-- 3. Basketball cup (round robin, indoor arenas)
-- ---------------------------------------------------------------------
CALL sp_schedule_match(3, 4, 8, 9,  (CURRENT_DATE - 2) + TIME '19:00');          -- match 10
CALL sp_schedule_match(3, 4, 9, 10, (CURRENT_DATE + 2) + TIME '19:00', 2);       -- match 11 (upcoming, court 2)
CALL sp_schedule_match(3, 3, 8, 10, (CURRENT_DATE + 5) + TIME '19:00');          -- match 12 (upcoming)

CALL sp_record_result(10, 78, 71, 'Nasir Hussain');


-- ---------------------------------------------------------------------
-- 4. Men's singles knockout (IBA Tennis Courts, 4 courts)
-- Q11: seeds follow the rankings:
--   seed 1 Usman Khalid (14), 2 Ali Haider (12), 3 Zain Siddiqui (16),
--   4 Hamza Rauf (11), 5 Bilal Ahmed (15), 6 Saad Mirza (13),
--   7 Omer Javed (18), 8 Faraz Hussain (17, unranked)
-- The draw makes the quarter-finals 1v8, 2v7, 3v6, 4v5 on courts 1-4.
-- ---------------------------------------------------------------------
CALL sp_make_knockout_draw(4, 5, (CURRENT_DATE - 3) + TIME '10:00');   -- matches 13-16

CALL sp_record_result(13, 2, 0, 'Saima Akhtar');   -- QF1 Usman Khalid (1) d. Faraz Hussain (8)
CALL sp_record_result(14, 2, 1, 'Rehan Siddiqui'); -- QF2 Ali Haider (2) d. Omer Javed (7)
CALL sp_record_result(15, 1, 2, 'Saima Akhtar');   -- QF3 Saad Mirza (6) upsets Zain Siddiqui (3)
CALL sp_record_result(16, 2, 1, 'Rehan Siddiqui'); -- QF4 Hamza Rauf (4) d. Bilal Ahmed (5)

-- Semi-finals (round 2): winner QF1 v winner QF4, winner QF2 v winner QF3
CALL sp_schedule_match(4, 5, 14, 11, (CURRENT_DATE - 1) + TIME '10:00', 1, 2);   -- match 17
CALL sp_schedule_match(4, 5, 12, 13, (CURRENT_DATE - 1) + TIME '10:00', 2, 2);   -- match 18
CALL sp_record_result(17, 2, 1, 'Saima Akhtar');   -- Usman Khalid d. Hamza Rauf
CALL sp_record_result(18, 2, 0, 'Rehan Siddiqui'); -- Ali Haider d. Saad Mirza

-- Final (round 3): seed 1 v seed 2, still to be played
CALL sp_schedule_match(4, 5, 14, 12, (CURRENT_DATE + 2) + TIME '16:00', 1, 3);   -- match 19 (upcoming)


-- ---------------------------------------------------------------------
-- 5. Doubles round robin (City Clay Courts). Q9: 3 pairs are too few for
--    a knockout draw, so every pair plays every other pair once.
--    Q14: one match per day per entry, so the three ties are on 3 days.
-- ---------------------------------------------------------------------
CALL sp_schedule_match(5, 6, 19, 20, (CURRENT_DATE - 2) + TIME '11:00');   -- match 20
CALL sp_schedule_match(5, 6, 20, 21, (CURRENT_DATE - 1) + TIME '11:00');   -- match 21
CALL sp_schedule_match(5, 6, 19, 21, (CURRENT_DATE + 1) + TIME '11:00');   -- match 22 (upcoming)

CALL sp_record_result(20, 2, 1, 'Farah Naz');
CALL sp_record_result(21, 0, 2, 'Farah Naz');


-- ---------------------------------------------------------------------
-- 6. Inter-university team championship (IBA Tennis Courts).
--    A tie is 3 rubbers (2 singles + 1 doubles), so scores are 2-1 or 3-0.
--    Ties run 14:00-17:00, after the singles draw has finished on court.
-- ---------------------------------------------------------------------
CALL sp_schedule_match(6, 5, 22, 23, (CURRENT_DATE - 4) + TIME '14:00', 1);   -- match 23
CALL sp_schedule_match(6, 5, 24, 25, (CURRENT_DATE - 4) + TIME '14:00', 2);   -- match 24
CALL sp_schedule_match(6, 5, 22, 24, (CURRENT_DATE - 2) + TIME '14:00', 1);   -- match 25
CALL sp_schedule_match(6, 5, 23, 25, (CURRENT_DATE - 2) + TIME '14:00', 2);   -- match 26
CALL sp_schedule_match(6, 5, 22, 25, (CURRENT_DATE + 1) + TIME '14:00', 1);   -- match 27 (upcoming)
CALL sp_schedule_match(6, 5, 23, 24, (CURRENT_DATE + 1) + TIME '14:00', 2);   -- match 28 (upcoming)

CALL sp_record_result(23, 2, 1, 'Imran Shah');   -- IBA 2-1 NED
CALL sp_record_result(24, 3, 0, 'Sadia Raza');   -- Habib 3-0 FAST
CALL sp_record_result(25, 1, 2, 'Imran Shah');   -- IBA 1-2 Habib
CALL sp_record_result(26, 2, 1, 'Sadia Raza');   -- NED 2-1 FAST


-- 7. Women's singles: 4 entries registered, no draw yet. In the demo, run
--    CALL sp_make_knockout_draw(7, 6, (CURRENT_DATE + 4) + TIME '10:00');


-- ---------------------------------------------------------------------
-- Player statistics, for completed matches only (trg_validate_match_stat).
-- Looked up by player name; the final check below fails loudly on a typo.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE stat_load (match_id INT, player VARCHAR(100), stat_type VARCHAR(30), stat_value INT);
INSERT INTO stat_load VALUES
-- football (goals per side never exceed the score)
(1, 'Usman Tariq', 'goals', 2),  (1, 'Kamran Baig', 'assists', 1),  (1, 'Rizwan Lashari', 'goals', 1),
(2, 'Noman Siddiqui', 'goals', 1), (2, 'Fahad Mirza', 'goals', 1),
(3, 'Haris Zaidi', 'goals', 1),  (3, 'Noman Siddiqui', 'goals', 1), (3, 'Sameer Naqvi', 'assists', 2),
(4, 'Rizwan Lashari', 'goals', 1), (4, 'Nabeel Jatoi', 'goals', 1), (4, 'Jawad Brohi', 'assists', 1),
-- cricket (runs per side never exceed the total)
(7, 'Babar Hashmi', 'runs', 78), (7, 'Arif Soomro', 'runs', 45), (7, 'Shahid Memon', 'wickets', 3),
(7, 'Junaid Rao', 'runs', 61),   (7, 'Kashan Mirza', 'runs', 38), (7, 'Asif Dar', 'wickets', 2),
(8, 'Owais Ghani', 'runs', 72),  (8, 'Junaid Rao', 'runs', 40),   (8, 'Wasif Naqvi', 'wickets', 2),
(8, 'Kashif Anwar', 'runs', 66), (8, 'Fawad Jamali', 'runs', 51), (8, 'Moiz Kalhoro', 'wickets', 3),
(9, 'Babar Hashmi', 'runs', 52), (9, 'Imtiaz Channa', 'wickets', 2), (9, 'Majid Pirzada', 'catches', 2),
(9, 'Zubair Hingoro', 'runs', 70), (9, 'Adnan Shar', 'wickets', 4),
-- basketball
(10, 'Mustafa Ilyas', 'points', 24), (10, 'Ali Zafar', 'points', 18), (10, 'Hassan Javed', 'rebounds', 11),
(10, 'Murtaza Khan', 'points', 27),  (10, 'Rohail Asghar', 'rebounds', 9),
-- men's singles (sets_won equals the score)
(13, 'Usman Khalid', 'sets_won', 2), (13, 'Usman Khalid', 'aces', 9), (13, 'Faraz Hussain', 'aces', 2),
(13, 'Faraz Hussain', 'double_faults', 5),
(14, 'Ali Haider', 'sets_won', 2),   (14, 'Ali Haider', 'aces', 6),   (14, 'Omer Javed', 'sets_won', 1),
(15, 'Zain Siddiqui', 'sets_won', 1), (15, 'Saad Mirza', 'sets_won', 2), (15, 'Saad Mirza', 'aces', 11),
(16, 'Hamza Rauf', 'sets_won', 2),   (16, 'Bilal Ahmed', 'sets_won', 1), (16, 'Bilal Ahmed', 'double_faults', 7),
(17, 'Usman Khalid', 'sets_won', 2), (17, 'Usman Khalid', 'aces', 12), (17, 'Hamza Rauf', 'sets_won', 1),
(18, 'Ali Haider', 'sets_won', 2),   (18, 'Ali Haider', 'aces', 8),
-- doubles
(20, 'Talal Ahmed', 'aces', 4), (20, 'Musa Lodhi', 'aces', 3),
(21, 'Junaid Siddiq', 'aces', 5), (21, 'Hamid Qureshi', 'double_faults', 4),
-- team championship (rubbers_won per side never exceed the score)
(23, 'Hasan Abidi', 'rubbers_won', 1), (23, 'Mikail Saeed', 'rubbers_won', 1), (23, 'Areeb Hashmi', 'rubbers_won', 1),
(24, 'Saif Ullah', 'rubbers_won', 1),  (24, 'Ahsan Zubair', 'rubbers_won', 1), (24, 'Saif Ullah', 'aces', 7),
(25, 'Hasan Abidi', 'rubbers_won', 1), (25, 'Saif Ullah', 'rubbers_won', 1),  (25, 'Ali Raza Kazmi', 'rubbers_won', 1),
(26, 'Areeb Hashmi', 'rubbers_won', 1), (26, 'Taha Rizwan', 'rubbers_won', 1), (26, 'Usama Tariq', 'rubbers_won', 1);

INSERT INTO match_stat (match_id, player_id, stat_type, stat_value)
SELECT s.match_id, p.player_id, s.stat_type, s.stat_value
FROM stat_load s JOIN player p ON p.name = s.player;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM match_stat) <> (SELECT COUNT(*) FROM stat_load) THEN
        RAISE EXCEPTION 'Sample data: a stat row names a player that does not exist';
    END IF;
END $$;
DROP TABLE stat_load;
