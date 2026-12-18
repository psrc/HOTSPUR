CREATE TABLE [dbo].[a52]
(
[ObjectID] [int] NOT NULL,
[OriginClassID] [int] NOT NULL,
[OriginID] [int] NULL,
[DestClassID] [int] NULL,
[DestID] [int] NULL,
[TopoRuleType] [int] NOT NULL,
[TopoRuleID] [int] NOT NULL,
[IsException] [int] NOT NULL,
[Shape] [sys].[geometry] NULL,
[GDB_GEOMATTR_DATA] [varbinary] (max) NULL,
[SDE_STATE_ID] [bigint] NOT NULL
) ON [PRIMARY]
GO
ALTER TABLE [dbo].[a52] ADD CONSTRAINT [A_g23_ck] CHECK (([Shape].[STSrid]=(2285)))
GO
ALTER TABLE [dbo].[a52] ADD CONSTRAINT [a52_rowid_ix1] PRIMARY KEY CLUSTERED ([ObjectID], [SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [GDB_125_IsExcept_a] ON [dbo].[a52] ([IsException]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [a52_state_ix2] ON [dbo].[a52] ([SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [G125multi_a] ON [dbo].[a52] ([TopoRuleID], [TopoRuleType], [OriginClassID], [OriginID], [DestClassID], [DestID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE SPATIAL INDEX [SA23_idx] ON [dbo].[a52] ([Shape]) USING geometry_auto_grid  WITH (BOUNDING_BOX = (-117104300, -99539600, 120385100, 101712900), CELLS_PER_OBJECT = 8) ON [PRIMARY]
GO
GRANT DELETE ON  [dbo].[a52] TO [PSRC\HShepard]
GO
GRANT INSERT ON  [dbo].[a52] TO [PSRC\HShepard]
GO
GRANT SELECT ON  [dbo].[a52] TO [PSRC\HShepard]
GO
GRANT UPDATE ON  [dbo].[a52] TO [PSRC\HShepard]
GO
GRANT DELETE ON  [dbo].[a52] TO [PSRC\KThomas]
GO
GRANT INSERT ON  [dbo].[a52] TO [PSRC\KThomas]
GO
GRANT SELECT ON  [dbo].[a52] TO [PSRC\KThomas]
GO
GRANT UPDATE ON  [dbo].[a52] TO [PSRC\KThomas]
GO
