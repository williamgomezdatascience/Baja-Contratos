-- Baja contratos (conversion de sintaxis SQL Server -> Oracle)

--Temp1

-- use BDPremierPrueba   -- no existe equivalente directo; se asume esquema/conexion ya apuntando a bdpremierprueba

BEGIN
   EXECUTE IMMEDIATE 'DROP TABLE PEDT008';
EXCEPTION
   WHEN OTHERS THEN
      IF SQLCODE != -942 THEN
         RAISE;
      END IF;
END;
/

CREATE TABLE PEDT008
AS
select
	    dt.NumAltair
	    ,dt.NumCredito
	    ,dt.TipoPersona
	    ,dt.SubProducto
	    ,dt.Opcion
	    ,dt.TipoIdentificacion
	    ,dt.NumeroIdentificacion
	    ,dt.FechaAlta
from (
			 select p008.*
						,row_number() over (partition by NumCredito order by FechaAlta desc) Cuenta
			 from (
						  select *
						  from PEDT008_Cliente_Contrato
						  where substr(NumCredito,1,2) in ('83','91')
					  ) p008
		   ) dt
where dt.Cuenta = 1
			 and dt.Opcion <> 'C';

CREATE INDEX PEDT008_IDX ON PEDT008 (NumCredito,NumeroIdentificacion);

--Temp2

BEGIN
   EXECUTE IMMEDIATE 'DROP TABLE BajasContrato';
EXCEPTION
   WHEN OTHERS THEN
      IF SQLCODE != -942 THEN
         RAISE;
      END IF;
END;
/

CREATE TABLE BajasContrato
AS
select prod.* 
from (
			 select t.* 
						,ROW_NUMBER() over (partition by PENUMCON, PENUMDOC order by fechaEnvio desc) cuenta
			 from BSNC.Arc_Productos t
			 where substr(PENUMCON,1,2) in ('83','91')
		  ) prod
where prod.cuenta = 1;

CREATE INDEX Productos_IDX ON BajasContrato (PENUMCON,PENUMDOC);

--Insercion Bajas

insert into BSNC.Arc_Productos
select 
		cre.Id AS PENUMCON--PENUMCON
		--,ccon.NumCredito
		,p08.TipoPersona AS PECALPAR--PECALPAR
		,nvl(p08.SubProducto,1) AS PECODSUB--PECODSUB
		,trunc(sysdate) AS PEFECBRB--PEFECBRB
		,'C' AS PEESTREL--PEESTREL
		,'OC' AS PEMOTBAJ--PEMOTBAJ
		,td.Tipo AS PETIPDOC--PETIPDOC
		,cre.NumeroIdentificacion AS PENUMDOC--PENUMDOC
		,substr(p08.FechaAlta,1,10) AS PEHSTAMP--PEHSTAMP
		,'B' AS PEOPCION--PEOPCION
		,sysdate AS fechaEnvio
		,null AS fecharespuesta
		,0 AS cargue
from (
			  select
				         Id
						,IdTipoIdentificacion
				        ,NumeroIdentificacion
				        ,SaldoPrestamo
				        ,EstadoPrestamo
						,FechaUltimoPagoRealizado
			  from BDPremierPrueba.Credito
			  where substr(Id,1,2) in ('83','91')
				           and FechaDesembolso is not null
				           and SaldoPrestamo = 0
				           and EstadoPrestamo in (900,901)
						   and IdTipoIdentificacion <> 3
		   ) cre
		   inner join BSNC.TipoDocumento td on td.Id = cre.IdTipoIdentificacion
		   inner join BajasContrato bc on bc.PENUMCON = cre.Id and bc.PENUMDOC = cre.NumeroIdentificacion
		   inner join PEDT008 p08 on p08.NumCredito = cre.Id and p08.NumeroIdentificacion = cre.NumeroIdentificacion
where bc.PEOPCION in ('A','M')
			 and p08.Opcion = 'A'
			 and cre.Id not in (select distinct NumeroCredito from BDPremierPrueba.Bajas_Garantias_Creditos_ReActivados)
fetch first 3000 rows only;

             --Data Archivo Bajas

             select distinct
		  PENUMCON
		  ,PECALPAR
		  ,PECODSUB
		  ,PEFECBRB
		  ,PEESTREL
		  ,PEMOTBAJ
		  ,PETIPDOC
		  ,PENUMDOC
		  ,PEHSTAMP
		  ,PEOPCION
		  ,fechaEnvio
from BSNC.Arc_Productos
where trunc(fechaEnvio) = trunc(sysdate)
and PEOPCION in ('B')
and cargue = 0;

--EstadoPrestamo == 900

select distinct
		  count(*) Contratos
		  ,PEOPCION PeOpcion
		  ,cre.EstadoPrestamo
		  ,trunc(fechaEnvio) fechaEnvio
from Credito cre
		  inner join  BSNC.Arc_Productos pro on pro.PENUMCON = cre.Id
where substr(cre.Id,1,2) in ('83','91')
			 and cre.SaldoPrestamo = 0
			 and cre.EstadoPrestamo in (900,901)
			 and pro.PEOPCION in ('B')
			 and pro.cargue = 0
			 and trunc(fechaEnvio) = (select trunc(max(fechaEnvio)) from BSNC.Arc_Productos)
group by pro.PEOPCION, pro.fechaEnvio, cre.EstadoPrestamo;

--EstadoPrestamo <> 900

select distinct
	      cre.NumCreditoBanco
	      ,cre.NumeroIdentificacion
	      ,cre.FechaApertura
	      ,cre.FechaDesembolso
	      ,cre.FechaUltimoPagoRealizado
	      ,cre.ValorOriginalPrestamo
	      ,cre.SaldoPrestamo
	      ,cre.EstadoPrestamo
from Credito cre
	       inner join BSNC.Arc_Productos pro on pro.PENUMCON = cre.Id and cre.NumeroIdentificacion = pro.PENUMDOC
where substr(cre.Id,1,2) in ('83','91')
		     and cre.FechaDesembolso is not null
			 and cre.SaldoPrestamo = 0
			 and cre.EstadoPrestamo not in (900,901)
			 and pro.PENUMCON not in (select distinct NumCredito from PEDT008)
order by 1 asc;

--
