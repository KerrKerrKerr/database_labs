USE [master]
GO
CREATE DATABASE [Библиотека (test)]
GO
USE [Библиотека (test)]
GO
/****** Object:  Table [dbo].[Авторы]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Авторы](
	[Id_автора] [int] NOT NULL,
	[Фамилия] [nvarchar](50) NOT NULL,
	[Имя] [nvarchar](20) NOT NULL,
	[Отчество] [nvarchar](20) NOT NULL,
 CONSTRAINT [PK_Авторы] PRIMARY KEY CLUSTERED
(
	[Id_автора] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[База]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[База](
	[ISBN] [int] NOT NULL,
	[Id_автора] [int] NOT NULL,
 CONSTRAINT [PK_База] PRIMARY KEY CLUSTERED
(
	[ISBN] ASC,
	[Id_автора] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[Каталог]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Каталог](
	[Код_знаний] [int] NOT NULL,
	[Наименование_области] [nvarchar](50) NOT NULL,
 CONSTRAINT [PK_Каталог] PRIMARY KEY CLUSTERED
(
	[Код_знаний] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[Книги]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Книги](
	[ISBN] [int] NOT NULL,
	[Название_книги] [nvarchar](100) NOT NULL,
	[Год_издания] [int] NULL,
	[Количество_страниц] [int] NULL,
	[Стоимость] [int] NULL,
 CONSTRAINT [PK_Книги] PRIMARY KEY CLUSTERED
(
	[ISBN] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[Область_знаний]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Область_знаний](
	[ISBN] [int] NOT NULL,
	[Код_знаний] [int] NOT NULL,
 CONSTRAINT [PK_Область_знаний] PRIMARY KEY CLUSTERED
(
	[ISBN] ASC,
	[Код_знаний] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[Читатели]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Читатели](
	[Номер_чит_билета] [int] NOT NULL,
	[ФИО] [nvarchar](50) NOT NULL,
	[Адрес] [nvarchar](100) NULL,
	[Телефон] [int] NULL,
	[Дата_рождения] [date] NOT NULL,
 CONSTRAINT [PK_Читатели] PRIMARY KEY CLUSTERED
(
	[Номер_чит_билета] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
/****** Object:  Table [dbo].[Экземпляр]    Script Date: 29.03.2017 0:02:09 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE TABLE [dbo].[Экземпляр](
	[Id_номер] [int] NOT NULL,
	[Присутствие] [bit] NOT NULL,
	[Дата_выдачи] [date] NULL,
	[Дата_возврата] [date] NULL,
	[ISBN] [int] NOT NULL,
	[Номер_чит_билета] [int] NULL,
 CONSTRAINT [PK_Экземпляр] PRIMARY KEY CLUSTERED
(
	[Id_номер] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON) ON [PRIMARY]
) ON [PRIMARY]

GO
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (1, N'Иванов', N'Петр', N'Исакович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (2, N'Воробьева', N'Елена', N'Викторовна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (3, N'Копцев', N'Константин', N'Олегович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (4, N'Егорова', N'Ольга', N'Петровна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (5, N'Жирова', N'Татьяна', N'Олеговна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (6, N'Голованов', N'Олег', N'Викторович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (7, N'Дьяконов', N'Петр', N'Петрович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (8, N'Ефимов', N'Ефим', N'Ефимович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (9, N'Петров', N'Иван', N'Сидорович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (10, N'Сидоров', N'Петр', N'Иванович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (11, N'Третьяков', N'Исак', N'Иванович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (12, N'Козина', N'Виктория', N'Викторовна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (13, N'Козак', N'Илья', N'Сименович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (14, N'Третьяк', N'Михаил', N'Иванович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (15, N'Петросян', N'Петр', N'Сидорович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (16, N'Миконян', N'Армен', N'Викторович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (17, N'Иманов', N'Исак', N'Иванович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (18, N'Толинов', N'Егор', N'Викторович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (19, N'Козак', N'Татьяна', N'Олеговна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (20, N'Возняк', N'Карен', N'Ашотович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (21, N'Тухляк', N'Тамара', N'Петровна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (22, N'Ивомина', N'Екатерина', N'Петровна')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (23, N'Дьячук', N'Петр', N'Петрович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (24, N'Видяшкин', N'Олег', N'Викторович')
INSERT [dbo].[Авторы] ([Id_автора], [Фамилия], [Имя], [Отчество]) VALUES (25, N'Уловина', N'Оксана', N'Геннадьевна')
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (100, 4)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (101, 5)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (102, 2)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (103, 25)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (104, 21)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (105, 21)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (106, 8)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (107, 4)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (108, 12)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (109, 9)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (110, 22)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (111, 11)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (112, 5)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (113, 6)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (114, 8)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (115, 1)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (116, 13)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (117, 19)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (118, 20)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (119, 11)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (120, 2)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (121, 3)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (122, 4)
INSERT [dbo].[База] ([ISBN], [Id_автора]) VALUES (123, 7)
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (100, N'Физика')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (101, N'Литература')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (102, N'Химия')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (103, N'Математика')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (104, N'Информатика')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (105, N'История')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (106, N'Русский язык')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (107, N'Испанский язык')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (108, N'Биология')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (109, N'Программирование')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (110, N'Творчество')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (111, N'Английский язык')
INSERT [dbo].[Каталог] ([Код_знаний], [Наименование_области]) VALUES (112, N'Иное')
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (100, N'Введение в Паскаль', 1998, 123, 1000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (101, N'Программирование на С++', 2001, 234, 2500)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (102, N'Delphi для чайников', 2004, 135, 1200)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (103, N'Начало программирования', 2000, 237, 900)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (104, N'Все о млекопитающих', 1999, 321, 1300)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (105, N'Киты', 1995, 100, 450)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (106, N'Стихи Есенина', 1980, 79, 400)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (107, N'Алгебра', 1990, 200, 1000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (108, N'Геометрия', 1992, 235, 900)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (109, N'Матанализ', 2001, 201, 3000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (110, N'Звери и человек', 2010, 100, 500)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (111, N'Мастер и Маргарита', 2000, 350, 2000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (112, N'Флора и фауна Сибири', 2004, 210, 1200)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (113, N'Океан', 2010, 100, 400)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (114, N'История России', 2007, 340, 2100)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (115, N'Жизнь Наполеона', 2000, 140, 1000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (116, N'История Рима', 1998, 200, 1300)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (117, N'Тарас Бульба', 1994, 150, 1000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (118, N'Иван Грозный', 1999, 300, 1200)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (119, N'Интернет для чайников', 2000, 120, 900)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (120, N'Варяги', 2003, 230, 2000)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (121, N'Человек и мир', 2010, 200, 1300)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (122, N'Вторая мировая война', 2015, 350, 1200)
INSERT [dbo].[Книги] ([ISBN], [Название_книги], [Год_издания], [Количество_страниц], [Стоимость]) VALUES (123, N'Жизнь замечательных людей', 2013, 125, 800)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (100, 109)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (101, 109)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (102, 109)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (103, 109)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (104, 108)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (105, 108)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (106, 110)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (107, 103)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (108, 103)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (109, 103)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (110, 108)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (111, 101)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (112, 108)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (113, 112)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (114, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (115, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (116, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (117, 101)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (118, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (119, 104)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (120, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (121, 112)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (122, 105)
INSERT [dbo].[Область_знаний] ([ISBN], [Код_знаний]) VALUES (123, 105)
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1000, N'Иванов А.В.', N'Киренского, 25', 2459045, CAST(0x3E1E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1001, N'Белова К.В.', N'Суворовский, 4', 2305674, CAST(0x531E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1002, N'Томич А.А.', N'Киренского, 21', 2202020, CAST(0xC31F0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1003, N'Иванова В.К.', N'Судак, 33', 2078653, CAST(0x201E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1004, N'Ваганов В.А.', N'Академгородок, 23', 2556677, CAST(0xB01E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1005, N'Неверова О.Г.', N'Соколовская, 22', 2090503, CAST(0x1B200B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1006, N'Неверов Р.Р.', N'Соколовская, 22', 2090502, CAST(0xAE1E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1007, N'Аксенова Т.О.', N' Аральская, 1', 2221122, CAST(0xA29C0500 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1008, N'Молокова А.А.', N'Тотмина, 5', 2987651, CAST(0x931E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1009, N'Аполон А.О.', N'Удалова, 56', 2009911, CAST(0x25210B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1010, N'Удалов К.Е.', N'Борисова, 1', 2012345, CAST(0xC41E0B00 AS Date))
INSERT [dbo].[Читатели] ([Номер_чит_билета], [ФИО], [Адрес], [Телефон], [Дата_рождения]) VALUES (1011, N'Трусов В.В.', N'Борисова, 10', 2043456, CAST(0xE11F0B00 AS Date))
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (1, 1, CAST(0x6E390B00 AS Date), CAST(0x77390B00 AS Date), 100, 1000)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (2, 0, CAST(0x803A0B00 AS Date), NULL, 100, 1005)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (3, 0, CAST(0xDB3A0B00 AS Date), NULL, 100, 1010)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (4, 1, NULL, NULL, 100, NULL)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (5, 1, CAST(0x6A3A0B00 AS Date), CAST(0xC73A0B00 AS Date), 100, 1001)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (6, 0, CAST(0x883A0B00 AS Date), NULL, 105, 1011)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (7, 0, CAST(0x883A0B00 AS Date), NULL, 107, 1011)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (8, 0, CAST(0x883A0B00 AS Date), NULL, 111, 1011)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (9, 1, CAST(0x883A0B00 AS Date), CAST(0xA83A0B00 AS Date), 123, 1004)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (10, 1, CAST(0xCB390B00 AS Date), CAST(0xE5390B00 AS Date), 103, 1002)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (11, 1, CAST(0xCF3A0B00 AS Date), CAST(0xDD3A0B00 AS Date), 101, 1000)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (12, 1, CAST(0xFA390B00 AS Date), CAST(0x243A0B00 AS Date), 109, 1006)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (13, 1, CAST(0xFA390B00 AS Date), CAST(0x243A0B00 AS Date), 113, 1006)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (14, 0, CAST(0xFA390B00 AS Date), NULL, 121, 1006)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (15, 1, CAST(0xA73A0B00 AS Date), CAST(0xBB3A0B00 AS Date), 120, 1008)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (16, 1, CAST(0x073A0B00 AS Date), CAST(0x223A0B00 AS Date), 111, 1004)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (17, 0, CAST(0xCD390B00 AS Date), NULL, 102, 1003)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (18, 1, NULL, NULL, 105, NULL)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (19, 1, CAST(0x883A0B00 AS Date), CAST(0xCF3A0B00 AS Date), 106, 1007)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (20, 1, CAST(0x803A0B00 AS Date), CAST(0x883A0B00 AS Date), 106, 1009)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (21, 1, CAST(0xCF390B00 AS Date), CAST(0xEA390B00 AS Date), 120, 1010)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (22, 0, CAST(0x803A0B00 AS Date), NULL, 122, 1010)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (23, 1, CAST(0x0B3A0B00 AS Date), CAST(0x4A3A0B00 AS Date), 123, 1002)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (24, 1, CAST(0xAF390B00 AS Date), CAST(0xB1390B00 AS Date), 108, 1004)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (25, 1, CAST(0x0C3A0B00 AS Date), CAST(0x473A0B00 AS Date), 104, 1002)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (26, 1, CAST(0x2B3A0B00 AS Date), CAST(0xC83A0B00 AS Date), 102, 1001)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (27, 1, CAST(0x83390B00 AS Date), CAST(0xA4390B00 AS Date), 104, 1008)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (28, 1, CAST(0x6F390B00 AS Date), CAST(0xAC390B00 AS Date), 108, 1010)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (29, 1, CAST(0xCF390B00 AS Date), CAST(0x4A3A0B00 AS Date), 110, 1005)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (30, 1, CAST(0x6B3A0B00 AS Date), CAST(0xA83A0B00 AS Date), 111, 1007)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (31, 1, CAST(0x8D3A0B00 AS Date), CAST(0xAB3A0B00 AS Date), 104, 1003)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (32, 1, CAST(0x633A0B00 AS Date), CAST(0x803A0B00 AS Date), 121, 1005)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (33, 1, CAST(0xEA390B00 AS Date), CAST(0x803A0B00 AS Date), 120, 1007)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (34, 1, CAST(0xCE390B00 AS Date), CAST(0x813A0B00 AS Date), 118, 1009)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (35, 0, CAST(0xEA390B00 AS Date), NULL, 103, 1011)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (36, 1, CAST(0x72390B00 AS Date), CAST(0xEA390B00 AS Date), 112, 1010)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (37, 1, CAST(0xEA390B00 AS Date), CAST(0x493A0B00 AS Date), 114, 1004)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (38, 1, CAST(0xAF390B00 AS Date), CAST(0x073A0B00 AS Date), 115, 1002)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (39, 1, CAST(0x2A3A0B00 AS Date), CAST(0x893A0B00 AS Date), 116, 1003)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (40, 1, CAST(0xCE390B00 AS Date), CAST(0x0A3A0B00 AS Date), 117, 1007)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (41, 0, CAST(0x293A0B00 AS Date), NULL, 119, 1008)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (42, 1, CAST(0xAB390B00 AS Date), CAST(0xEA390B00 AS Date), 120, 1006)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (43, 1, NULL, NULL, 119, NULL)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (44, 1, NULL, NULL, 116, NULL)
INSERT [dbo].[Экземпляр] ([Id_номер], [Присутствие], [Дата_выдачи], [Дата_возврата], [ISBN], [Номер_чит_билета]) VALUES (45, 1, NULL, NULL, 115, NULL)
ALTER TABLE [dbo].[База]  WITH CHECK ADD  CONSTRAINT [FK_База_Авторы] FOREIGN KEY([Id_автора])
REFERENCES [dbo].[Авторы] ([Id_автора])
GO
ALTER TABLE [dbo].[База] CHECK CONSTRAINT [FK_База_Авторы]
GO
ALTER TABLE [dbo].[База]  WITH CHECK ADD  CONSTRAINT [FK_База_Книги] FOREIGN KEY([ISBN])
REFERENCES [dbo].[Книги] ([ISBN])
GO
ALTER TABLE [dbo].[База] CHECK CONSTRAINT [FK_База_Книги]
GO
ALTER TABLE [dbo].[Область_знаний]  WITH CHECK ADD  CONSTRAINT [FK_Область_знаний_Каталог] FOREIGN KEY([Код_знаний])
REFERENCES [dbo].[Каталог] ([Код_знаний])
GO
ALTER TABLE [dbo].[Область_знаний] CHECK CONSTRAINT [FK_Область_знаний_Каталог]
GO
ALTER TABLE [dbo].[Область_знаний]  WITH CHECK ADD  CONSTRAINT [FK_Область_знаний_Книги] FOREIGN KEY([ISBN])
REFERENCES [dbo].[Книги] ([ISBN])
GO
ALTER TABLE [dbo].[Область_знаний] CHECK CONSTRAINT [FK_Область_знаний_Книги]
GO
ALTER TABLE [dbo].[Экземпляр]  WITH CHECK ADD  CONSTRAINT [FK_Экземпляр_Книги1] FOREIGN KEY([ISBN])
REFERENCES [dbo].[Книги] ([ISBN])
GO
ALTER TABLE [dbo].[Экземпляр] CHECK CONSTRAINT [FK_Экземпляр_Книги1]
GO
ALTER TABLE [dbo].[Экземпляр]  WITH CHECK ADD  CONSTRAINT [FK_Экземпляр_Читатели] FOREIGN KEY([Номер_чит_билета])
REFERENCES [dbo].[Читатели] ([Номер_чит_билета])
GO
ALTER TABLE [dbo].[Экземпляр] CHECK CONSTRAINT [FK_Экземпляр_Читатели]
GO
USE [master]
GO
ALTER DATABASE [Библиотека (test)] SET  READ_WRITE
GO
