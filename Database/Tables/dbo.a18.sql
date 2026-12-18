CREATE TABLE [dbo].[a18]
(
[OBJECTID] [int] NOT NULL,
[Scenario_ID] [int] NULL,
[projID] [nvarchar] (25) COLLATE SQL_Latin1_General_CP1_CI_AS NOT NULL,
[version] [int] NOT NULL,
[ScenarioName] [nvarchar] (50) COLLATE SQL_Latin1_General_CP1_CI_AS NULL,
[intProjID] [int] NULL,
[SDE_STATE_ID] [bigint] NOT NULL
) ON [PRIMARY]
GO
ALTER TABLE [dbo].[a18] ADD CONSTRAINT [a18_rowid_ix1] PRIMARY KEY NONCLUSTERED ([OBJECTID], [SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
CREATE NONCLUSTERED INDEX [a18_state_ix2] ON [dbo].[a18] ([SDE_STATE_ID]) WITH (FILLFACTOR=100) ON [PRIMARY]
GO
