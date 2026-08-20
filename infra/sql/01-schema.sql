-- Auto-generated schema for Fabric Mirroring sample (Kawasaki Kisen handson)

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO


IF OBJECT_ID(N'dbo.Todofuken', N'U') IS NOT NULL DROP TABLE dbo.Todofuken;
GO
CREATE TABLE dbo.Todofuken (
    [トドウフケン] NVARCHAR(50) NULL,
    [都道府県] NVARCHAR(50) NOT NULL,
    [ローマ字] NVARCHAR(50) NULL,
    [地域名ローマ字] NVARCHAR(50) NULL,
    [地域] NVARCHAR(50) NULL,
    CONSTRAINT [PK_Todofuken] PRIMARY KEY CLUSTERED ([都道府県])
);
GO

IF OBJECT_ID(N'dbo.Shohinkubun', N'U') IS NOT NULL DROP TABLE dbo.Shohinkubun;
GO
CREATE TABLE dbo.Shohinkubun (
    [区分コード] INT NOT NULL,
    [区分名] NVARCHAR(50) NULL,
    [説明] NVARCHAR(MAX) NULL,
    [図] NVARCHAR(MAX) NULL,
    CONSTRAINT [PK_Shohinkubun] PRIMARY KEY CLUSTERED ([区分コード])
);
GO

IF OBJECT_ID(N'dbo.Unsogaisha', N'U') IS NOT NULL DROP TABLE dbo.Unsogaisha;
GO
CREATE TABLE dbo.Unsogaisha (
    [運送コード] INT NOT NULL,
    [運送会社] NVARCHAR(50) NULL,
    [電話番号] NVARCHAR(50) NULL,
    CONSTRAINT [PK_Unsogaisha] PRIMARY KEY CLUSTERED ([運送コード])
);
GO

IF OBJECT_ID(N'dbo.Siiresaki', N'U') IS NOT NULL DROP TABLE dbo.Siiresaki;
GO
CREATE TABLE dbo.Siiresaki (
    [仕入先コード] INT NOT NULL,
    [フリガナ] NVARCHAR(50) NULL,
    [仕入先名] NVARCHAR(50) NULL,
    [担当者名] NVARCHAR(50) NULL,
    [部署] NVARCHAR(50) NULL,
    [郵便番号] NVARCHAR(50) NULL,
    [トドウフケン] NVARCHAR(50) NULL,
    [都道府県] NVARCHAR(50) NULL,
    [住所1] NVARCHAR(50) NULL,
    [住所2] NVARCHAR(50) NULL,
    [電話番号] NVARCHAR(50) NULL,
    [ファクシミリ] NVARCHAR(50) NULL,
    [ホームページ] NVARCHAR(50) NULL,
    CONSTRAINT [PK_Siiresaki] PRIMARY KEY CLUSTERED ([仕入先コード])
);
GO

IF OBJECT_ID(N'dbo.Shain', N'U') IS NOT NULL DROP TABLE dbo.Shain;
GO
CREATE TABLE dbo.Shain (
    [社員コード] INT NOT NULL,
    [フリガナ] NVARCHAR(50) NULL,
    [氏名] NVARCHAR(50) NULL,
    [在籍支社] NVARCHAR(50) NULL,
    [部署名] NVARCHAR(50) NULL,
    [誕生日] DATETIME2(3) NULL,
    [入社日] DATETIME2(3) NULL,
    [自宅郵便番号] NVARCHAR(50) NULL,
    [自宅都道府県] NVARCHAR(50) NULL,
    [自宅住所1] NVARCHAR(50) NULL,
    [自宅住所2] NVARCHAR(50) NULL,
    [自宅電話番号] NVARCHAR(50) NULL,
    [内線] NVARCHAR(50) NULL,
    [写真] NVARCHAR(50) NULL,
    [プロフィール] NVARCHAR(MAX) NULL,
    CONSTRAINT [PK_Shain] PRIMARY KEY CLUSTERED ([社員コード])
);
GO

IF OBJECT_ID(N'dbo.Tokuisaki', N'U') IS NOT NULL DROP TABLE dbo.Tokuisaki;
GO
CREATE TABLE dbo.Tokuisaki (
    [得意先コード] INT NOT NULL,
    [フリガナ] NVARCHAR(50) NULL,
    [得意先名] NVARCHAR(50) NULL,
    [担当者名] NVARCHAR(50) NULL,
    [部署] NVARCHAR(50) NULL,
    [郵便番号] NVARCHAR(50) NULL,
    [トドウフケン] NVARCHAR(50) NULL,
    [都道府県] NVARCHAR(50) NULL,
    [住所1] NVARCHAR(50) NULL,
    [住所2] NVARCHAR(255) NULL,
    [電話番号] NVARCHAR(50) NULL,
    [ファクシミリ] NVARCHAR(50) NULL,
    CONSTRAINT [PK_Tokuisaki] PRIMARY KEY CLUSTERED ([得意先コード])
);
GO

IF OBJECT_ID(N'dbo.Shohin', N'U') IS NOT NULL DROP TABLE dbo.Shohin;
GO
CREATE TABLE dbo.Shohin (
    [商品コード] INT NOT NULL,
    [フリガナ] NVARCHAR(50) NULL,
    [商品名] NVARCHAR(50) NULL,
    [仕入先コード] INT NULL,
    [区分コード] INT NULL,
    [梱包単位] NVARCHAR(50) NULL,
    [単価] DECIMAL(18,4) NULL,
    [在庫] INT NULL,
    [発注済] INT NULL,
    [発注点] INT NULL,
    [生産中止] INT NULL,
    CONSTRAINT [PK_Shohin] PRIMARY KEY CLUSTERED ([商品コード])
);
GO

IF OBJECT_ID(N'dbo.Juchu', N'U') IS NOT NULL DROP TABLE dbo.Juchu;
GO
CREATE TABLE dbo.Juchu (
    [受注コード] INT NOT NULL,
    [得意先コード] INT NULL,
    [社員コード] INT NULL,
    [出荷先名] NVARCHAR(50) NULL,
    [出荷先郵便番号] NVARCHAR(50) NULL,
    [出荷先都道府県] NVARCHAR(50) NULL,
    [出荷先住所1] NVARCHAR(50) NULL,
    [出荷先住所2] NVARCHAR(255) NULL,
    [運送区分] DECIMAL(18,4) NULL,
    [受注日] DATETIME2(3) NULL,
    [締切日] DATETIME2(3) NULL,
    [出荷日] DATETIME2(3) NULL,
    [運送料] DECIMAL(18,4) NULL,
    CONSTRAINT [PK_Juchu] PRIMARY KEY CLUSTERED ([受注コード])
);
GO

IF OBJECT_ID(N'dbo.Juchumeisai', N'U') IS NOT NULL DROP TABLE dbo.Juchumeisai;
GO
CREATE TABLE dbo.Juchumeisai (
    [受注コード] INT NOT NULL,
    [商品コード] INT NOT NULL,
    [単価] DECIMAL(18,4) NULL,
    [数量] INT NULL,
    [割引] DECIMAL(18,4) NULL,
    CONSTRAINT [PK_Juchumeisai] PRIMARY KEY CLUSTERED ([受注コード], [商品コード])
);
GO