CREATE TABLE [dbo].[a43]
(
[OBJECTID] [int] NOT NULL,
[ScreenLineID] [int] NOT NULL,
[Name] [nvarchar] (35) COLLATE SQL_Latin1_General_CP1_CI_AS NOT NULL,
[Description] [nvarchar] (255) COLLATE SQL_Latin1_General_CP1_CI_AS NOT NULL,
[InServiceDate] [datetime2] NOT NULL,
[OutServiceDate] [datetime2] NOT NULL,
[dateLastUpdated] [datetime2] NOT NULL,
[Enabled] [smallint] NULL,
[Shape] [sys].[geometry] NULL,
[GDB_GEOMATTR_DATA] [varbinary] (max) NULL,
[SDE_STATE_ID] [bigint] NOT NULL
) ON [PRIMARY]
GO
ALTER TABLE [dbo].[a43] ADD CONSTRAINT [A_g14_ck] CHECK (([SHAPE].[STSrid]=(2285)))
GO
ALTER TABLE [dbo].[a43] ADD CONSTRAINT [a43_rowid_ix1] PRIMARY KEY CLUSTERED ([OBJECTID], [SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [a43_state_ix2] ON [dbo].[a43] ([SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE SPATIAL INDEX [SA14_idx] ON [dbo].[a43] ([Shape]) USING geometry_auto_grid  WITH (BOUNDING_BOX = (1155484.2352941176, -86565.2352941177, 1510613.1176470588, 479203.4705882353), CELLS_PER_OBJECT = 8) ON [PRIMARY]
GO
GRANT DELETE ON  [dbo].[a43] TO [PSRC\HShepard]
GO
GRANT INSERT ON  [dbo].[a43] TO [PSRC\HShepard]
GO
GRANT SELECT ON  [dbo].[a43] TO [PSRC\HShepard]
GO
GRANT UPDATE ON  [dbo].[a43] TO [PSRC\HShepard]
GO
GRANT DELETE ON  [dbo].[a43] TO [PSRC\KThomas]
GO
GRANT INSERT ON  [dbo].[a43] TO [PSRC\KThomas]
GO
GRANT SELECT ON  [dbo].[a43] TO [PSRC\KThomas]
GO
GRANT UPDATE ON  [dbo].[a43] TO [PSRC\KThomas]
GO
