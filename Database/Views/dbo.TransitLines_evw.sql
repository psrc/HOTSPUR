SET QUOTED_IDENTIFIER ON
GO
SET ANSI_NULLS ON
GO
CREATE VIEW [dbo].[TransitLines_evw] AS SELECT b.OBJECTID + 0 OBJECTID,b.LineID,b.TimePeriod,b.TransLineNo,b.Mode,b.VehicleType,b.Headway,b.Speed,b.Operator,b.InServiceDate,b.OutServiceDate,b.Seats,b.CapacityVehicles,b.ProjID,b.ProjDBS,b.Path,b.dateLastUpdated,b.DateCreated,b.LastEditor,b.EditNotes,b.Processing,b.Enabled,b.UL2,b.Headway_AM,b.Headway_MD,b.Headway_PM,b.Headway_EV,b.Headway_NI,b.light_rail,b.TransitType,b.RouteID,b.RepTripID,b.Description,b.created_user,b.created_date,b.last_edited_user,b.last_edited_date,b.Version,b.frequent,b.Shape,b.GDB_GEOMATTR_DATA,b.OBJECTID - b.OBJECTID SDE_STATE_ID,b.transit_scenario,b.Field FROM DBO.TRANSITLINES b LEFT JOIN  (SELECT SDE_DELETES_ROW_ID,SDE_STATE_ID FROM DBO.d42 WHERE SDE_STATE_ID = 0 AND DELETED_AT IN (SELECT l.lineage_id FROM dbo.SDE_states s INNER JOIN dbo.SDE_state_lineages l ON l.lineage_name = s.lineage_name WHERE s.state_id = dbo.SDE_get_view_state() AND l.lineage_id <= s.state_id ) ) d ON b.OBJECTID = d.SDE_DELETES_ROW_ID WHERE d.SDE_STATE_ID IS NULL UNION ALL SELECT a.OBJECTID + 0 OBJECTID,a.LineID,a.TimePeriod,a.TransLineNo,a.Mode,a.VehicleType,a.Headway,a.Speed,a.Operator,a.InServiceDate,a.OutServiceDate,a.Seats,a.CapacityVehicles,a.ProjID,a.ProjDBS,a.Path,a.dateLastUpdated,a.DateCreated,a.LastEditor,a.EditNotes,a.Processing,a.Enabled,a.UL2,a.Headway_AM,a.Headway_MD,a.Headway_PM,a.Headway_EV,a.Headway_NI,a.light_rail,a.TransitType,a.RouteID,a.RepTripID,a.Description,a.created_user,a.created_date,a.last_edited_user,a.last_edited_date,a.Version,a.frequent,a.Shape,a.GDB_GEOMATTR_DATA,a.SDE_STATE_ID,a.transit_scenario,a.Field FROM DBO.a42 a LEFT JOIN (SELECT SDE_DELETES_ROW_ID,SDE_STATE_ID FROM DBO.d42 WHERE DELETED_AT IN (SELECT l.lineage_id FROM dbo.SDE_states s INNER JOIN dbo.SDE_state_lineages l ON l.lineage_name = s.lineage_name WHERE s.state_id = dbo.SDE_get_view_state() AND l.lineage_id <= s.state_id ) ) d ON (a.OBJECTID = d.SDE_DELETES_ROW_ID) AND  (a.SDE_STATE_ID = d.SDE_STATE_ID) WHERE a.SDE_STATE_ID IN (SELECT l.lineage_id FROM dbo.SDE_states s INNER JOIN dbo.SDE_state_lineages l ON l.lineage_name = s.lineage_name WHERE s.state_id = dbo.SDE_get_view_state() AND l.lineage_id <= s.state_id ) AND d.SDE_STATE_ID IS NULL 
GO
SET QUOTED_IDENTIFIER ON
GO
SET ANSI_NULLS ON
GO
CREATE TRIGGER [dbo].[v42_delete]  ON [dbo].[TransitLines_evw] INSTEAD OF DELETE AS 
BEGIN
IF @@rowcount = 0 RETURN
DECLARE @ret INTEGER
DECLARE @current_state BIGINT
-- Check if we are already in an edit session.
DECLARE @g_state_id BIGINT
DECLARE @g_protected CHAR(1)
DECLARE @g_is_default CHAR(1)
DECLARE @g_version_id INTEGER
DECLARE @state_is_set INTEGER
EXECUTE dbo.SDE_get_globals @g_state_id OUTPUT,@g_protected OUTPUT,@g_is_default OUTPUT,@g_version_id OUTPUT,@state_is_set OUTPUT
IF (@g_version_id = -1) AND (@g_is_default = '0')
BEGIN
  RAISERROR ('User must call edit_version before editing the view.',16,-1)
  RETURN
END

IF (@g_version_id = -1) AND (@g_is_default = '1') AND (@state_is_set = 1)
BEGIN
  RAISERROR ('Cannot call set_current_version before editing default version. Call set_default before editing.',16,-1)
  RETURN
END

IF @g_version_id != -1  -- standard editing
BEGIN
  EXECUTE @ret = dbo.SDE_current_version_writable @current_state OUTPUT
  IF @ret <> 0 RETURN
END
ELSE -- default version editing
  SET @current_state = @g_state_id
DECLARE @row_id INTEGER
DECLARE @old_state_id BIGINT
DECLARE @new_state BIGINT
DECLARE @current_lineage BIGINT
DECLARE @spatial_column INTEGER
DECLARE @edit_cnt INTEGER
DECLARE @error_string NVARCHAR(256)

SELECT @current_lineage = lineage_name  FROM dbo.SDE_states
  WHERE state_id = @current_state
DECLARE del_cursor CURSOR FOR SELECT OBJECTID,SDE_STATE_ID FROM deleted
OPEN del_cursor
FETCH NEXT FROM del_cursor INTO @row_id, @old_state_id
WHILE @@FETCH_STATUS = 0
BEGIN
  IF @g_is_default = '0'
  BEGIN
    IF (@old_state_id != @current_state)
      INSERT INTO DBO.d42 VALUES (@old_state_id,@row_id,@current_state)
    ELSE
    BEGIN
      DELETE FROM DBO.a42 WHERE OBJECTID = @row_id AND SDE_STATE_ID = @current_state
    END
  END
  ELSE
  BEGIN -- editing default version
    SELECT @edit_cnt = COUNT(*)
    FROM dbo.SDE_state_lineages
    WHERE lineage_id = @current_state AND lineage_id IN
      (SELECT DISTINCT lineage_id
       FROM dbo.SDE_state_lineages
       WHERE lineage_name IN
        (SELECT lineage_name
         FROM dbo.SDE_state_lineages
         WHERE lineage_id IN
          (SELECT DELETED_AT
           FROM DBO.d42 WITH (TABLOCKX,HOLDLOCK)
           WHERE SDE_DELETES_ROW_ID = @row_id
             AND DELETED_AT > @current_state)))

    if @current_state = 0
    BEGIN
      IF @edit_cnt > 0
      BEGIN
        EXECUTE @ret = dbo.SDE_new_branch_state @current_state, @current_lineage, @new_state OUTPUT
        IF @ret <> 0
        BEGIN
          CLOSE del_cursor
          DEALLOCATE del_cursor
          SET @error_string = 'The DEFAULT version continues to be modified, commit, rollback or re-execute the last statement to proceed.'
          RAISERROR (@error_string,16,-1)
          RETURN
        END
        SET @current_state = @new_state
        INSERT INTO DBO.d42 (DELETED_AT,SDE_DELETES_ROW_ID,SDE_STATE_ID) VALUES
         (@current_state, @row_id, @old_state_id)
      END
      ELSE
        DELETE FROM DBO.TRANSITLINES WHERE OBJECTID = @row_id
    END
    ELSE -- @current_state > 0
    BEGIN
      IF @old_state_id != @current_state
      BEGIN
        IF @edit_cnt > 0
        BEGIN
          EXECUTE @ret = dbo.SDE_new_branch_state @current_state, @current_lineage, @new_state OUTPUT
          IF @ret <> 0
          BEGIN
            CLOSE del_cursor
            DEALLOCATE del_cursor
            SET @error_string = 'The DEFAULT version continues to be modified, commit, rollback or re-execute the last statement to proceed.'
            RAISERROR (@error_string,16,-1)
            RETURN
          END
          SET @current_state = @new_state
        END
        INSERT INTO DBO.d42 (DELETED_AT,SDE_DELETES_ROW_ID,SDE_STATE_ID) VALUES
           (@current_state, @row_id, @old_state_id)
      END
      ELSE
      BEGIN
        IF @edit_cnt > 0
        BEGIN
          EXECUTE @ret = dbo.SDE_new_branch_state @current_state, @current_lineage, @new_state OUTPUT
          IF @ret <> 0
          BEGIN
            CLOSE del_cursor
            DEALLOCATE del_cursor
            SET @error_string = 'The DEFAULT version continues to be modified, commit, rollback or re-execute the last statement to proceed.'
            RAISERROR (@error_string,16,-1)
            RETURN
          END
          SET @current_state = @new_state
          INSERT INTO DBO.d42 (DELETED_AT,SDE_DELETES_ROW_ID,SDE_STATE_ID) VALUES
           (@current_state, @row_id, @old_state_id)
        END
        ELSE
          DELETE FROM DBO.a42
            WHERE OBJECTID = @row_id AND SDE_STATE_ID = @old_state_id
      END

    END
  END
  FETCH NEXT FROM del_cursor INTO @row_id, @old_state_id
END
CLOSE del_cursor
DEALLOCATE del_cursor
IF (SELECT COUNT (*) FROM dbo.SDE_mvtables_modified WHERE state_id = @current_state AND registration_id = 42) = 0
 AND @current_state > 0
EXECUTE dbo.SDE_mvmodified_table_insert 42, @current_state
END
GO
SET QUOTED_IDENTIFIER ON
GO
SET ANSI_NULLS ON
GO
CREATE TRIGGER [dbo].[v42_insert] ON [dbo].[TransitLines_evw] INSTEAD OF INSERT AS 
BEGIN
DECLARE @rowcount INTEGER
SET @rowcount = @@rowcount
IF @rowcount = 0 RETURN
-- Check if we are already in an edit session.
DECLARE @g_state_id BIGINT
DECLARE @g_protected CHAR(1)
DECLARE @g_is_default CHAR(1)
DECLARE @g_version_id INTEGER
DECLARE @state_is_set INTEGER
EXECUTE dbo.SDE_get_globals @g_state_id OUTPUT,@g_protected OUTPUT,@g_is_default OUTPUT,@g_version_id OUTPUT,@state_is_set OUTPUT
IF (@g_version_id = -1) AND (@g_is_default = '0')
BEGIN
  RAISERROR ('User must call edit_version before editing the view.',16,-1)
  RETURN
END

IF (@g_version_id = -1) AND (@g_is_default = '1') AND (@state_is_set = 1)
BEGIN
  RAISERROR ('Cannot call set_current_version before editing default version. Call set_default before editing.',16,-1)
  RETURN
END

DECLARE @ret INTEGER
DECLARE @current_state BIGINT
IF @g_version_id != -1  -- standard editing
BEGIN
  EXECUTE @ret = dbo.SDE_current_version_writable @current_state OUTPUT
  IF @ret <> 0 RETURN
END
ELSE -- default version editing
  SET @current_state = @g_state_id
DECLARE @next_row_id BIGINT
DECLARE @num_ids INTEGER
DECLARE @return_row_id BIGINT
DECLARE @num_return_ids INTEGER
DECLARE @archive_oid BIGINT
IF @rowcount = 1
BEGIN
  SELECT @next_row_id = OBJECTID FROM inserted
    IF (@next_row_id IS NULL)
    BEGIN
    EXECUTE DBO.i42_get_ids 2, 1, @next_row_id OUTPUT, @num_ids OUTPUT
    IF @num_ids > 1
    BEGIN
      SET @return_row_id = @next_row_id + 1
      SET @num_return_ids = @num_ids - 1
      EXECUTE DBO.i42_return_ids 2, @return_row_id, @num_return_ids
    END
  END

  -- If editing state 0, then the insert being performed
  -- must be written to the base table, not the adds table

  IF @current_state = 0
  BEGIN
  INSERT INTO DBO.TRANSITLINES
  (OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,transit_scenario,Field)
  SELECT 
  @next_row_id,i.LineID,i.TimePeriod,i.TransLineNo,i.Mode,i.VehicleType,i.Headway,i.Speed,i.Operator,i.InServiceDate,i.OutServiceDate,i.Seats,i.CapacityVehicles,i.ProjID,i.ProjDBS,i.Path,i.dateLastUpdated,i.DateCreated,i.LastEditor,i.EditNotes,i.Processing,i.Enabled,i.UL2,i.Headway_AM,i.Headway_MD,i.Headway_PM,i.Headway_EV,i.Headway_NI,i.light_rail,i.TransitType,i.RouteID,i.RepTripID,i.Description,i.created_user,i.created_date,i.last_edited_user,i.last_edited_date,i.Version,i.frequent,i.Shape,NULL,i.transit_scenario,i.Field  FROM inserted i
  END
  ELSE
  BEGIN
  INSERT INTO DBO.a42
  (OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
  SELECT 
  @next_row_id,i.LineID,i.TimePeriod,i.TransLineNo,i.Mode,i.VehicleType,i.Headway,i.Speed,i.Operator,i.InServiceDate,i.OutServiceDate,i.Seats,i.CapacityVehicles,i.ProjID,i.ProjDBS,i.Path,i.dateLastUpdated,i.DateCreated,i.LastEditor,i.EditNotes,i.Processing,i.Enabled,i.UL2,i.Headway_AM,i.Headway_MD,i.Headway_PM,i.Headway_EV,i.Headway_NI,i.light_rail,i.TransitType,i.RouteID,i.RepTripID,i.Description,i.created_user,i.created_date,i.last_edited_user,i.last_edited_date,i.Version,i.frequent,i.Shape,NULL,@current_state,i.transit_scenario,i.Field  FROM inserted i
  END
END
ELSE
BEGIN
  --Multi-row insert, need to cursor through the changes.
  DECLARE ins_cursor CURSOR FOR
  SELECT OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field
  FROM inserted
  DECLARE @col1 int
  DECLARE @col2 int
  DECLARE @col3 smallint
  DECLARE @col4 nvarchar(25) 
  DECLARE @col5 nvarchar(25) 
  DECLARE @col6 smallint
  DECLARE @col7 numeric(6,2) 
  DECLARE @col8 numeric(5,2) 
  DECLARE @col9 smallint
  DECLARE @col10 smallint
  DECLARE @col11 smallint
  DECLARE @col12 smallint
  DECLARE @col13 smallint
  DECLARE @col14 nvarchar(25) 
  DECLARE @col15 nvarchar(10) 
  DECLARE @col16 smallint
  DECLARE @col17 datetime2
  DECLARE @col18 datetime2
  DECLARE @col19 nvarchar(25) 
  DECLARE @col20 nvarchar(256) 
  DECLARE @col21 int
  DECLARE @col22 smallint
  DECLARE @col23 smallint
  DECLARE @col24 numeric(38,8) 
  DECLARE @col25 numeric(38,8) 
  DECLARE @col26 numeric(38,8) 
  DECLARE @col27 numeric(38,8) 
  DECLARE @col28 numeric(38,8) 
  DECLARE @col29 smallint
  DECLARE @col30 smallint
  DECLARE @col31 nvarchar(50) 
  DECLARE @col32 nvarchar(50) 
  DECLARE @col33 nvarchar(50) 
  DECLARE @col34 nvarchar(255) 
  DECLARE @col35 datetime2
  DECLARE @col36 nvarchar(255) 
  DECLARE @col37 datetime2
  DECLARE @col38 int
  DECLARE @col39 smallint
  DECLARE @col40 geometry
  DECLARE @col41 varbinary(max) 
  DECLARE @col42 bigint
  DECLARE @col43 int
  DECLARE @col44 int
  OPEN ins_cursor
  FETCH NEXT FROM ins_cursor INTO @col1,@col2,@col3,@col4,@col5,@col6,@col7,@col8,@col9,@col10,@col11,@col12,@col13,@col14,@col15,@col16,@col17,@col18,@col19,@col20,@col21,@col22,@col23,@col24,@col25,@col26,@col27,@col28,@col29,@col30,@col31,@col32,@col33,@col34,@col35,@col36,@col37,@col38,@col39,@col40,@col41,@col42,@col43,@col44
  WHILE @@FETCH_STATUS = 0
  BEGIN
    EXECUTE DBO.i42_get_ids 2, 1, @next_row_id OUTPUT, @num_ids OUTPUT
    IF @num_ids > 1
    BEGIN
      SET @return_row_id = @next_row_id + 1
      SET @num_return_ids = @num_ids - 1
      EXECUTE DBO.i42_return_ids 2, @return_row_id, @num_return_ids
    END
    IF @current_state = 0
    BEGIN
      -- If editing state 0, then the insert being performed
      -- must be written to the base table, not the adds table

      INSERT INTO DBO.TRANSITLINES
      (OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,transit_scenario,Field)
      VALUES (@next_row_id,@col2,@col3,@col4,@col5,@col6,@col7,@col8,@col9,@col10,@col11,@col12,@col13,@col14,@col15,@col16,@col17,@col18,@col19,@col20,@col21,@col22,@col23,@col24,@col25,@col26,@col27,@col28,@col29,@col30,@col31,@col32,@col33,@col34,@col35,@col36,@col37,@col38,@col39,@col40,NULL,@col43,@col44 )
    END
    ELSE
    BEGIN
      INSERT INTO DBO.a42
      (OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
      VALUES (@next_row_id,@col2,@col3,@col4,@col5,@col6,@col7,@col8,@col9,@col10,@col11,@col12,@col13,@col14,@col15,@col16,@col17,@col18,@col19,@col20,@col21,@col22,@col23,@col24,@col25,@col26,@col27,@col28,@col29,@col30,@col31,@col32,@col33,@col34,@col35,@col36,@col37,@col38,@col39,@col40,NULL,@current_state,@col43,@col44 )
    END

    FETCH NEXT FROM ins_cursor INTO @col1,@col2,@col3,@col4,@col5,@col6,@col7,@col8,@col9,@col10,@col11,@col12,@col13,@col14,@col15,@col16,@col17,@col18,@col19,@col20,@col21,@col22,@col23,@col24,@col25,@col26,@col27,@col28,@col29,@col30,@col31,@col32,@col33,@col34,@col35,@col36,@col37,@col38,@col39,@col40,@col41,@col42,@col43,@col44
  END
  CLOSE ins_cursor
  DEALLOCATE ins_cursor
END
IF (SELECT COUNT (*) FROM dbo.SDE_mvtables_modified WHERE state_id = @current_state AND registration_id = 42) = 0
 AND @current_state > 0
EXECUTE dbo.SDE_mvmodified_table_insert 42, @current_state
END
GO
SET QUOTED_IDENTIFIER ON
GO
SET ANSI_NULLS ON
GO
CREATE TRIGGER [dbo].[v42_update]  ON [dbo].[TransitLines_evw] INSTEAD OF UPDATE AS 
BEGIN
IF @@rowcount = 0 RETURN
DECLARE @current_state BIGINT
DECLARE @ret INTEGER
-- Check if we are already in an edit session.
DECLARE @g_state_id BIGINT
DECLARE @g_protected CHAR(1)
DECLARE @g_is_default CHAR(1)
DECLARE @g_version_id INTEGER
DECLARE @state_is_set INTEGER
EXECUTE dbo.SDE_get_globals @g_state_id OUTPUT,@g_protected OUTPUT,@g_is_default OUTPUT,@g_version_id OUTPUT,@state_is_set OUTPUT
IF (@g_version_id = -1) AND (@g_is_default = '0')
BEGIN
  RAISERROR ('User must call edit_version before editing the view.',16,-1)
  RETURN
END

IF (@g_version_id = -1) AND (@g_is_default = '1') AND (@state_is_set = 1)
BEGIN
  RAISERROR ('Cannot call set_current_version before editing default version. Call set_default before editing.',16,-1)
  RETURN
END

IF @g_version_id != -1  -- standard editing
BEGIN
  EXECUTE @ret = dbo.SDE_current_version_writable @current_state OUTPUT
  IF @ret <> 0 RETURN
END
ELSE -- default version editing
  SET @current_state = @g_state_id
DECLARE @new_state BIGINT
DECLARE @current_lineage BIGINT
DECLARE @edit_cnt INTEGER
DECLARE @error_string NVARCHAR(256)

SELECT @current_lineage = lineage_name  FROM dbo.SDE_states
  WHERE state_id = @current_state
IF UPDATE(OBJECTID)
BEGIN
  DECLARE @row_count INTEGER
  SELECT @row_count = COUNT(*) FROM deleted
  IF @row_count > 1 OR (SELECT COUNT(*) FROM inserted i INNER JOIN deleted d
  ON i.OBJECTID = d.OBJECTID) != @row_count
  BEGIN
    RAISERROR ('Attempted update of SDE row id column.',16,-1)
    RETURN
  END
END
DECLARE @new_row_id INTEGER
DECLARE @old_row_id INTEGER
DECLARE @old_state_id BIGINT
DECLARE @new_spatial_column geometry
DECLARE @old_spatial_column geometry
DECLARE updt_cursor CURSOR FOR SELECT d.OBJECTID,d.SDE_STATE_ID,i.SHAPE,d.SHAPE,
 i.OBJECTID,
 i.LineID,
 i.TimePeriod,
 i.TransLineNo,
 i.Mode,
 i.VehicleType,
 i.Headway,
 i.Speed,
 i.Operator,
 i.InServiceDate,
 i.OutServiceDate,
 i.Seats,
 i.CapacityVehicles,
 i.ProjID,
 i.ProjDBS,
 i.Path,
 i.dateLastUpdated,
 i.DateCreated,
 i.LastEditor,
 i.EditNotes,
 i.Processing,
 i.Enabled,
 i.UL2,
 i.Headway_AM,
 i.Headway_MD,
 i.Headway_PM,
 i.Headway_EV,
 i.Headway_NI,
 i.light_rail,
 i.TransitType,
 i.RouteID,
 i.RepTripID,
 i.Description,
 i.created_user,
 i.created_date,
 i.last_edited_user,
 i.last_edited_date,
 i.Version,
 i.frequent,
 i.GDB_GEOMATTR_DATA,
 i.transit_scenario,
 i.Field
  FROM inserted i INNER JOIN deleted d
  ON i.OBJECTID = d.OBJECTID
DECLARE @upd_OBJECTID int
DECLARE @upd_LineID int
DECLARE @upd_TimePeriod smallint
DECLARE @upd_TransLineNo nvarchar(25) 
DECLARE @upd_Mode nvarchar(25) 
DECLARE @upd_VehicleType smallint
DECLARE @upd_Headway numeric(6,2) 
DECLARE @upd_Speed numeric(5,2) 
DECLARE @upd_Operator smallint
DECLARE @upd_InServiceDate smallint
DECLARE @upd_OutServiceDate smallint
DECLARE @upd_Seats smallint
DECLARE @upd_CapacityVehicles smallint
DECLARE @upd_ProjID nvarchar(25) 
DECLARE @upd_ProjDBS nvarchar(10) 
DECLARE @upd_Path smallint
DECLARE @upd_dateLastUpdated datetime2
DECLARE @upd_DateCreated datetime2
DECLARE @upd_LastEditor nvarchar(25) 
DECLARE @upd_EditNotes nvarchar(256) 
DECLARE @upd_Processing int
DECLARE @upd_Enabled smallint
DECLARE @upd_UL2 smallint
DECLARE @upd_Headway_AM numeric(38,8) 
DECLARE @upd_Headway_MD numeric(38,8) 
DECLARE @upd_Headway_PM numeric(38,8) 
DECLARE @upd_Headway_EV numeric(38,8) 
DECLARE @upd_Headway_NI numeric(38,8) 
DECLARE @upd_light_rail smallint
DECLARE @upd_TransitType smallint
DECLARE @upd_RouteID nvarchar(50) 
DECLARE @upd_RepTripID nvarchar(50) 
DECLARE @upd_Description nvarchar(50) 
DECLARE @upd_created_user nvarchar(255) 
DECLARE @upd_created_date datetime2
DECLARE @upd_last_edited_user nvarchar(255) 
DECLARE @upd_last_edited_date datetime2
DECLARE @upd_Version int
DECLARE @upd_frequent smallint
DECLARE @upd_GDB_GEOMATTR_DATA varbinary(max) 
DECLARE @upd_transit_scenario int
DECLARE @upd_Field int
OPEN updt_cursor
FETCH NEXT FROM updt_cursor INTO @old_row_id, @old_state_id, @new_spatial_column, @old_spatial_column, @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @upd_GDB_GEOMATTR_DATA, @upd_transit_scenario, @upd_Field
WHILE @@FETCH_STATUS = 0
BEGIN
  IF @g_is_default = '0'
  BEGIN
    IF (@old_state_id != @current_state)
    BEGIN
     IF @old_spatial_column IS NOT NULL AND NOT UPDATE(SHAPE)
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
         VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, @upd_GDB_GEOMATTR_DATA, @current_state, @upd_transit_scenario, @upd_Field)

     ELSE
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
          VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, NULL, @current_state, @upd_transit_scenario, @upd_Field)

     INSERT INTO DBO.d42 VALUES (@old_state_id, @old_row_id, @current_state)
    END
    ELSE
    BEGIN
     IF @old_spatial_column IS NOT NULL AND UPDATE(SHAPE)
UPDATE DBO.a42 SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = NULL ,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id  AND SDE_STATE_ID = @current_state
     ELSE
     UPDATE DBO.a42 SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = @upd_GDB_GEOMATTR_DATA,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id  AND SDE_STATE_ID = @current_state

    END
  END
  ELSE
  BEGIN
    SELECT @edit_cnt = COUNT(*)
    FROM dbo.SDE_state_lineages
    WHERE lineage_id = @current_state AND lineage_id IN
      (SELECT DISTINCT lineage_id
       FROM dbo.SDE_state_lineages
       WHERE lineage_name IN
        (SELECT lineage_name
         FROM dbo.SDE_state_lineages
         WHERE lineage_id IN
          (SELECT DELETED_AT
           FROM DBO.d42 WITH (TABLOCKX,HOLDLOCK)
           WHERE SDE_DELETES_ROW_ID = @old_row_id
             AND DELETED_AT > @current_state)))

    IF @current_state = 0
    BEGIN
      IF @edit_cnt > 0
      BEGIN
        EXECUTE @ret = dbo.SDE_new_branch_state @current_state, @current_lineage, @new_state OUTPUT
        IF @ret <> 0
        BEGIN
          CLOSE updt_cursor
          DEALLOCATE updt_cursor
          SET @error_string = 'The DEFAULT version continues to be modified, commit, rollback or re-execute the last statement to proceed.'
          RAISERROR (@error_string,16,-1)
          RETURN
        END
        SET @current_state = @new_state
        IF @old_spatial_column IS NOT NULL AND NOT UPDATE(SHAPE)
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
         VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, @upd_GDB_GEOMATTR_DATA, @current_state, @upd_transit_scenario, @upd_Field)

     ELSE
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
          VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, NULL, @current_state, @upd_transit_scenario, @upd_Field)

        INSERT INTO DBO.d42 (DELETED_AT,SDE_DELETES_ROW_ID,SDE_STATE_ID) VALUES (@current_state, @old_row_id, @old_state_id)
      END
      ELSE
      BEGIN
        IF @old_spatial_column IS NOT NULL AND UPDATE(SHAPE)
UPDATE DBO.TRANSITLINES SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = NULL ,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id 
     ELSE
     UPDATE DBO.TRANSITLINES SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = @upd_GDB_GEOMATTR_DATA,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id 

      END
    END
    ELSE
    BEGIN
      IF (@old_state_id != @current_state)
      BEGIN
        IF @edit_cnt > 0
        BEGIN
          EXECUTE @ret = dbo.SDE_new_branch_state @current_state, @current_lineage, @new_state OUTPUT
          IF @ret <> 0
          BEGIN
            CLOSE updt_cursor
            DEALLOCATE updt_cursor
            SET @error_string = 'The DEFAULT version continues to be modified, commit, rollback or re-execute the last statement to proceed.'
            RAISERROR (@error_string,16,-1)
            RETURN
          END
          SET @current_state = @new_state
        END
        IF @old_spatial_column IS NOT NULL AND NOT UPDATE(SHAPE)
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
         VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, @upd_GDB_GEOMATTR_DATA, @current_state, @upd_transit_scenario, @upd_Field)

     ELSE
INSERT INTO DBO.a42 (
OBJECTID,LineID,TimePeriod,TransLineNo,Mode,VehicleType,Headway,Speed,Operator,InServiceDate,OutServiceDate,Seats,CapacityVehicles,ProjID,ProjDBS,Path,dateLastUpdated,DateCreated,LastEditor,EditNotes,Processing,Enabled,UL2,Headway_AM,Headway_MD,Headway_PM,Headway_EV,Headway_NI,light_rail,TransitType,RouteID,RepTripID,Description,created_user,created_date,last_edited_user,last_edited_date,Version,frequent,Shape,GDB_GEOMATTR_DATA,SDE_STATE_ID,transit_scenario,Field)
          VALUES(  @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @new_spatial_column, NULL, @current_state, @upd_transit_scenario, @upd_Field)

        INSERT INTO DBO.d42 (DELETED_AT,SDE_DELETES_ROW_ID,SDE_STATE_ID) VALUES (@current_state, @old_row_id, @old_state_id)
      END
      ELSE
      BEGIN
        IF @old_spatial_column IS NOT NULL AND UPDATE(SHAPE)
UPDATE DBO.a42 SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = NULL ,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id  AND SDE_STATE_ID = @current_state
     ELSE
     UPDATE DBO.a42 SET LineID = @upd_LineID,TimePeriod = @upd_TimePeriod,TransLineNo = @upd_TransLineNo,Mode = @upd_Mode,VehicleType = @upd_VehicleType,Headway = @upd_Headway,Speed = @upd_Speed,Operator = @upd_Operator,InServiceDate = @upd_InServiceDate,OutServiceDate = @upd_OutServiceDate,Seats = @upd_Seats,CapacityVehicles = @upd_CapacityVehicles,ProjID = @upd_ProjID,ProjDBS = @upd_ProjDBS,Path = @upd_Path,dateLastUpdated = @upd_dateLastUpdated,DateCreated = @upd_DateCreated,LastEditor = @upd_LastEditor,EditNotes = @upd_EditNotes,Processing = @upd_Processing,Enabled = @upd_Enabled,UL2 = @upd_UL2,Headway_AM = @upd_Headway_AM,Headway_MD = @upd_Headway_MD,Headway_PM = @upd_Headway_PM,Headway_EV = @upd_Headway_EV,Headway_NI = @upd_Headway_NI,light_rail = @upd_light_rail,TransitType = @upd_TransitType,RouteID = @upd_RouteID,RepTripID = @upd_RepTripID,Description = @upd_Description,created_user = @upd_created_user,created_date = @upd_created_date,last_edited_user = @upd_last_edited_user,last_edited_date = @upd_last_edited_date,Version = @upd_Version,frequent = @upd_frequent,Shape = @new_spatial_column,GDB_GEOMATTR_DATA = @upd_GDB_GEOMATTR_DATA,transit_scenario = @upd_transit_scenario,Field = @upd_Field 
WHERE OBJECTID = @old_row_id  AND SDE_STATE_ID = @current_state

      END
    END

  END
FETCH NEXT FROM updt_cursor INTO @old_row_id, @old_state_id, @new_spatial_column, @old_spatial_column, @upd_OBJECTID, @upd_LineID, @upd_TimePeriod, @upd_TransLineNo, @upd_Mode, @upd_VehicleType, @upd_Headway, @upd_Speed, @upd_Operator, @upd_InServiceDate, @upd_OutServiceDate, @upd_Seats, @upd_CapacityVehicles, @upd_ProjID, @upd_ProjDBS, @upd_Path, @upd_dateLastUpdated, @upd_DateCreated, @upd_LastEditor, @upd_EditNotes, @upd_Processing, @upd_Enabled, @upd_UL2, @upd_Headway_AM, @upd_Headway_MD, @upd_Headway_PM, @upd_Headway_EV, @upd_Headway_NI, @upd_light_rail, @upd_TransitType, @upd_RouteID, @upd_RepTripID, @upd_Description, @upd_created_user, @upd_created_date, @upd_last_edited_user, @upd_last_edited_date, @upd_Version, @upd_frequent, @upd_GDB_GEOMATTR_DATA, @upd_transit_scenario, @upd_Field
END
CLOSE updt_cursor
DEALLOCATE updt_cursor
IF (SELECT COUNT (*) FROM dbo.SDE_mvtables_modified WHERE state_id = @current_state AND registration_id = 42) = 0
 AND @current_state > 0
  EXECUTE dbo.SDE_mvmodified_table_insert 42, @current_state
END
GO
GRANT DELETE ON  [dbo].[TransitLines_evw] TO [PSRC\HShepard]
GO
GRANT INSERT ON  [dbo].[TransitLines_evw] TO [PSRC\HShepard]
GO
GRANT SELECT ON  [dbo].[TransitLines_evw] TO [PSRC\HShepard]
GO
GRANT UPDATE ON  [dbo].[TransitLines_evw] TO [PSRC\HShepard]
GO
GRANT DELETE ON  [dbo].[TransitLines_evw] TO [PSRC\KThomas]
GO
GRANT INSERT ON  [dbo].[TransitLines_evw] TO [PSRC\KThomas]
GO
GRANT SELECT ON  [dbo].[TransitLines_evw] TO [PSRC\KThomas]
GO
GRANT UPDATE ON  [dbo].[TransitLines_evw] TO [PSRC\KThomas]
GO
