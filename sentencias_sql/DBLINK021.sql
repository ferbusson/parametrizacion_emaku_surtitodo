DROP TABLE IF EXISTS aux_args;
CREATE TEMP TABLE aux_args AS
SELECT
	ndocumento
FROM
	documentos
WHERE
	ndocumento = '?' AND
	codigo_tipo IN ('NM');


--2 Valida si el tercero del documento es nuevo
DROP TABLE IF EXISTS ngeneral;
CREATE TEMP TABLE ngeneral AS 
SELECT
	id_char
FROM
	general g,
	tercero_def t,
	aux_args a
WHERE
	a.ndocumento=t.ndocumento AND
	t.id=g.id
EXCEPT
SELECT
	id_char
FROM
	dblink((SELECT cnx FROM remote_cnx),'SELECT id_char FROM general') AS g(id_char character(15));

--3 Valida si hay usuarios de sistema nuevos
DROP TABLE IF EXISTS ngeneralu;
CREATE TEMP TABLE ngeneralu AS 
SELECT
	id_char
FROM
	general g,
	usuarios u
WHERE
	u.id_usuario=g.id
EXCEPT
SELECT
	id_char
FROM
	dblink((SELECT cnx FROM remote_cnx),'SELECT id_char FROM general') AS g(id_char character(15));


--5 El tercero del documento y los terceros de usuarios se unen
INSERT INTO 
	ngeneral
SELECT
	id_char
FROM
	ngeneralu; 

DROP TABLE IF EXISTS aux_tipo_tercero;
CREATE TEMP TABLE aux_tipo_tercero AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'DROP TABLE IF EXISTS ngeneral_ealmacen;
			CREATE TABLE ngeneral_ealmacen (id_char CHARACTER(15));'));

DROP TABLE IF EXISTS aux_tipo_tercero;
CREATE TEMP TABLE aux_tipo_tercero AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO ngeneral_ealmacen SELECT '''||id_char||''''))
FROM
	ngeneral;


--7 Inserta nuevos terceros en:general
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO general(
				id_char,
				dv,
				nombre1,
				nombre2,
				apellido1,
				apellido2,
				razon_social)
			 VALUES(
				'''||g.id_char||''',
				'''||COALESCE(g.dv,'')||''',
				'''||COALESCE(g.nombre1,'')||''',
				'''||COALESCE(g.nombre2,'')||''',
				'''||COALESCE(g.apellido1,'')||''',
				'''||COALESCE(g.apellido2,'')||''',
				'''||COALESCE(g.razon_social,'')||''')'))
FROM
	(SELECT
		g.id_char,
		g.dv,
		g.nombre1,
		g.nombre2,
		g.apellido1,
		g.apellido2,
		g.razon_social
	FROM
		general g,
		ngeneral as foo
	WHERE
		g.id_char=foo.id_char) AS g; 

--8 Inserta nuevos terceros en: tipo_tercero
DROP TABLE IF EXISTS aux_tipo_tercero;
CREATE TEMP TABLE aux_tipo_tercero AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO tipo_tercero(
				nombre)
			 VALUES(
				'''||foo.nombre||''')'))
FROM
	(SELECT
		nombre
	FROM
		tipo_tercero
	EXCEPT
	SELECT
		nombre
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT nombre FROM tipo_tercero') AS g(nombre character varying (40))) AS foo;


--9 Inserta nuevos terceros en: perfiles
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO perfiles(id,tipo)
			 VALUES('||p.id||','''||p.tipo||''')'))
FROM	
	(SELECT 
		g.id,
		CAST('002' as character(3)) as tipo
	FROM 
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS g(id int,id_char character(15)),
		ngeneral n
	WHERE 
		g.id_char=n.id_char
	EXCEPT
	SELECT
		g.id,
		g.tipo
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,tipo FROM perfiles') AS g(id int,tipo character(15))) as p;
	

--10 Inserta nuevos terceros en: propiedad_tercero
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO propiedad_tercero(id,codigo)
			 VALUES('||gr.id||','''||ttr.codigo||''')'))
FROM	
	dblink((SELECT cnx FROM remote_cnx),'SELECT id, g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id INTEGER,id_char character VARYING(15)),
	dblink((SELECT cnx FROM remote_cnx),'SELECT codigo,nombre FROM tipo_tercero') AS ttr(codigo INTEGER,nombre character VARYING(40)),
	tipo_tercero ttl,
	(SELECT
		g.id_char,
		tt.nombre
	FROM
		ngeneral n,
		general g,
		propiedad_tercero pt,
		tipo_tercero tt
	WHERE
		n.id_char = g.id_char AND
		g.id = pt.id AND
		pt.codigo = tt.codigo
        EXCEPT
        SELECT
		ptr.id_char,
		ptr.nombre
        FROM
		dblink((SELECT cnx FROM remote_cnx),
		'SELECT 
			g.id_char,
			tt.nombre 
		FROM 
			propiedad_tercero pt, 
			general g,
			ngeneral_tregalo ntr,
			tipo_tercero tt 
		WHERE 
			ntr.id_char = g.id_char AND
			pt.id = g.id AND 
			pt.codigo = tt.codigo') AS ptr(id_char CHARACTER(14),nombre CHARACTER VARYING(40))) as ptr
WHERE
	ptr.id_char = gr.id_char AND
	ptr.nombre = ttl.nombre AND
	ttl.nombre = ttr.nombre;

--11 Inserta nuevos terceros en: perfil_tercero
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO perfil_tercero(id,id_regimen,id_catalogo,retiene,estado,id_actividad_economica)
			 VALUES(
				 '||id||',
				 '''||id_regimen||''',
				 '||id_catalogo||',
				 '''||COALESCE(retiene,'f')||''',
				 '''||estado||''',
				 '''||id_actividad_economica||''')'))
FROM	
	(SELECT 
		g.id,
		COALESCE(pt.id_regimen,'1') AS id_regimen,
		COALESCE(pt.id_catalogo,1) AS id_catalogo,
		COALESCE(pt.retiene,FALSE) AS retiene,
		COALESCE(pt.estado,FALSE) AS estado,
		COALESCE(pt.id_actividad_economica,'121') AS id_actividad_economica
	FROM
		(SELECT
			g.id_char
		FROM
			general g
		EXCEPT
		SELECT 
			pt.id_char
		FROM 
			dblink((SELECT cnx FROM remote_cnx),'SELECT id_char FROM perfil_tercero p,general g WHERE g.id=p.id') AS pt(id_char character(15))) as pt1,	
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS g(id int,id_char character(15)) ,
		ngeneral n,
		general gl,
		perfil_tercero pt
	WHERE 
		g.id_char=n.id_char and
		pt.id=gl.id and
		gl.id_char=n.id_char and
		pt1.id_char=g.id_char) as p;

--12 Inserta nuevas direcciones
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO direcciones(id,id_pais,id_dep,municipio,descripcion,direccion)
			 VALUES(
				 '||id||',
				 '''||id_pais||''',
				 '''||id_dep||''',
				 '''||municipio||''',
				 '''||descripcion||''',
				 '''||direccion||''')'))
FROM	
	(SELECT DISTINCT
		gr.id,
		d.id_pais,
		d.id_dep,
		d.municipio,
		d.descripcion,
		d.direccion
	FROM 
		general gl,
		(SELECT
			dir.id_direccion,
			dir.id,
			dir.id_pais,
			dir.id_dep,
			dir.municipio,
			dir.descripcion,
			dir.direccion
		FROM
			direcciones dir,
			(SELECT 
				id,
				MAX(id_direccion) AS id_direccion
			FROM
				direcciones
			GROUP BY
				id) AS foo 
		WHERE
			dir.id_direccion = foo.id_direccion) AS d,
		ngeneral n,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE n.id_char = g.id_char') AS gr(id int8,id_char character(15))
	WHERE 
		n.id_char = gl.id_char AND
		n.id_char = gr.id_char AND
		d.id=gl.id
	EXCEPT
	SELECT
		id,
		id_pais,
		id_dep,
		municipio,
		descripcion,
		direccion
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT
							dir.id,
							dir.id_pais,
							dir.id_dep,
							dir.municipio,
							dir.descripcion,
							dir.direccion
						FROM
							direcciones dir,
							ngeneral_tregalo n,
							general g,
							(SELECT 
								id,
								MAX(id_direccion) AS id_direccion
							FROM
								direcciones
							GROUP BY
								id) AS foo 
						WHERE
							dir.id_direccion = foo.id_direccion AND
							g.id_char = n.id_char AND
							g.id = dir.id') AS t(id bigint,
										id_pais character(3),
										id_dep character(3),
										municipio character(3),
										descripcion character varying(50),
										direccion character varying(50))) as d;

--13 Inserta nuevos telefonos
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO telefonos(id,clase,id_pais,id_dep,municipio,descripcion,numero)
			 VALUES(
				 '||id||',
				 '''||clase||''',
				 '''||id_pais||''',
				 '''||id_dep||''',
				 '''||municipio||''',
				 '''||descripcion||''',
				 '''||numero||''')'))
FROM	
	(SELECT DISTINCT
		gr.id,
		t.clase,
		t.id_pais,
		t.id_dep,
		t.municipio,
		t.descripcion,
		t.numero
	FROM 
		general gl,
		(SELECT
			tel.id_telefono,
			tel.id,
			tel.clase,
			tel.id_pais,
			tel.id_dep,
			tel.municipio,
			tel.descripcion,
			tel.numero
		FROM
			telefonos tel,
			(SELECT 
				id,
				MAX(id_telefono) AS id_telefono
			FROM
				telefonos
			GROUP BY
				id) AS foo 
		WHERE
			tel.id_telefono = foo.id_telefono) AS t,
		ngeneral n,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))
	WHERE 
		n.id_char = gl.id_char AND
		n.id_char = gr.id_char AND
		t.id=gl.id
	EXCEPT
	SELECT
		t.id,
		t.clase,
		t.id_pais,
		t.id_dep,
		t.municipio,
		t.descripcion,
		t.numero
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT
							tel.id,
							tel.clase,
							tel.id_pais,
							tel.id_dep,
							tel.municipio,
							tel.descripcion,
							tel.numero
						FROM
							general g,
							ngeneral_tregalo n,
							telefonos tel,
							(SELECT 
								id,
								MAX(id_telefono) AS id_telefono
							FROM
								telefonos
							GROUP BY
								id) AS foo 
						WHERE
							tel.id_telefono = foo.id_telefono AND
							g.id_char = n.id_char AND
							g.id = tel.id') AS t(id bigint,
										clase CHARACTER(2),
										id_pais character(3),
										id_dep character(3),
										municipio character(3),
										descripcion character varying(50),
										numero character varying(20))) as t;


--14 Inserta nuevos tipo_documento
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO tipo_documento(
				codigo_tipo,
				descripcion,
				documento_nota,
				id_tipo_documento_niifs)
			 VALUES('''||td.codigo_tipo||''',
				'''||td.descripcion||''',
				'''||COALESCE(td.documento_nota,'f')||''',
				'||td.id_tipo_documento_niifs||')'))

FROM
	tipo_documento td,
	(SELECT
		td.codigo_tipo
	FROM
		tipo_documento td,
		aux_args a,
		documentos d
	WHERE
		a.ndocumento = d.ndocumento AND
		d.codigo_tipo = td.codigo_tipo
	EXCEPT
	SELECT
		codigo_tipo
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT
								codigo_tipo
							FROM
								tipo_documento') AS tdr(
										codigo_tipo character(2))) AS foo
WHERE
	foo.codigo_tipo = td.codigo_tipo;



--15 Inserta en usuarios
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO usuarios(
				id_usuario,
				login)
			 VALUES('''||gr.id||''',
				'''||foo.login||''')'))
FROM
	dblink((SELECT cnx FROM remote_cnx),'SELECT id,id_char FROM general') AS gr(id int8,id_char character(15)),
	general gl,
	usuarios u,
	(SELECT
		u.login
	FROM
		usuarios u,
		general gl
	WHERE
		u.id_usuario = gl.id
	EXCEPT
	SELECT
		ur.login
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT g.id_char,u.login FROM usuarios u,general g WHERE u.id_usuario = g.id') AS ur(id_char CHARACTER(14),login character(10))) AS foo
WHERE
	foo.login = u.login AND
	u.id_usuario = gl.id AND
	gr.id_char = gl.id_char;

DROP TABLE IF EXISTS terceros_libro_auxiliar;
CREATE TEMP TABLE terceros_libro_auxiliar AS
SELECT DISTINCT
	g.id_char
FROM
	libro_auxiliar l,
	aux_args r,
	general g
WHERE
	l.ndocumento  = r.ndocumento AND
	l.id_tercero = g.id;

DROP TABLE IF EXISTS terceros_tercero_def;
CREATE TEMP TABLE terceros_tercero_def AS
SELECT DISTINCT
	g.id_char
FROM
	tercero_def t,
	aux_args r,
	general g
WHERE
	t.ndocumento  = r.ndocumento AND
	t.id = g.id;

DROP TABLE IF EXISTS aux_tipo_tercero;
CREATE TEMP TABLE aux_tipo_tercero AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'DROP TABLE IF EXISTS ngeneral_ealmacen;
			CREATE TABLE ngeneral_ealmacen (id_char CHARACTER(15));'));

DROP TABLE IF EXISTS aux_tipo_tercero;
CREATE TEMP TABLE aux_tipo_tercero AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO ngeneral_ealmacen SELECT '''||id_char||''''))
FROM
	(SELECT DISTINCT
		id_char
	FROM
		(SELECT
			id_char
		FROM
			terceros_libro_auxiliar
		UNION ALL
		SELECT
			id_char
		FROM
			terceros_tercero_def) AS foo) AS foo;


--Borra info_documento
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			info_documento
		USING
			documentos d
		WHERE
			info_documento.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra tercero_def
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			tercero_def
		USING
			documentos d
		WHERE
			tercero_def.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra libro_auxiliar
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			libro_auxiliar
		USING
			documentos d
		WHERE
			libro_auxiliar.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra libro_auxiliar_niifs
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			libro_auxiliar_niifs
		USING
			documentos d
		WHERE
			libro_auxiliar_niifs.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra cartera con nfactura
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			cartera
		USING
			documentos d
		WHERE
			cartera.nfactura=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra cartera con ncomprobante
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			cartera
		USING
			documentos d
		WHERE
			cartera.ncomprobante=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra obs_documento
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			obs_documento
		USING
			documentos d
		WHERE
			obs_documento.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--Borra registro_modificacion
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			registro_modificacion
		USING
			documentos d
		WHERE
			registro_modificacion.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

	
--Borra documento
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
		'DELETE FROM
			documentos
		USING
			documentos d
		WHERE
			documentos.ndocumento=d.ndocumento AND
			d.numero='''||d.numero||''' AND
			d.codigo_tipo='''||d.codigo_tipo||''''))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;


--16 Inserta en documentos
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO documentos(codigo_tipo,numero,fecha,estado)
			 VALUES('''||d.codigo_tipo||''','''||d.numero||''','''||d.fecha||''','||d.estado||')'))
FROM
	documentos d,
	aux_args r
WHERE
	d.ndocumento=r.ndocumento;

--17 Inserta en info_documento *
DROP TABLE IF EXISTS aux_glgr; 
CREATE TEMP TABLE aux_glgr AS 
SELECT
	g2.id AS idl,
	gr2.id AS idr
FROM
	general g2,
	dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr2(id int8,id_char character(15))
WHERE
	g2.id_char = gr2.id_char;



DROP TABLE IF EXISTS cnx_remote; 
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				info_documento(
				ndocumento,
				id_usuario,
				id_caja,
				id_vendedor,
				vencimiento,
				rf_documento,
				ex_documento,
				fechap,
				procesado,
				id_proceso_documento,
				rf_documento2)
			   VALUES(
				currval(''documentos_ndocumento_seq''),
				'||id_usuario||',
				'||COALESCE(id_caja::CHARACTER(5),'NULL')||',
				'||COALESCE(id_vendedor::CHARACTER(5),'NULL')||',
				'||COALESCE(vencimiento,0)||',
				'||COALESCE(rf_documento::CHARACTER(20),'NULL')||',
				'''||COALESCE(ex_documento,'')||''',
				'''||COALESCE(fechap,'1900-01-01')||''',
				'||COALESCE(procesado,'f')||',
				'||COALESCE(id_proceso_documento::CHARACTER(4),'NULL')||',
				'||COALESCE(rf_documento2::CHARACTER(20),'NULL')||')'))
FROM
	(SELECT 
		gr.id AS id_usuario,
		g2.idr AS id_caja,
		g3.idr AS id_vendedor,
		i.vencimiento,
		NULL AS rf_documento,
		i.ex_documento,
		i.fechap,
		i.procesado,
		i.id_proceso_documento,
		NULL AS rf_documento2
	FROM
		aux_args r,	
		general gl,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,id_char FROM general') AS gr(id int8,id_char character(15)),
		info_documento i
	LEFT OUTER JOIN
		aux_glgr AS g2
	ON
		i.id_caja = g2.idl
	LEFT OUTER JOIN
		aux_glgr AS g3
	ON
		i.id_vendedor = g3.idl
	WHERE
		r.ndocumento = i.ndocumento AND
		i.id_usuario = gl.id AND
		gl.id_char = gr.id_char) AS foo;


--18 Inserta en obs_documento
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO obs_documento(ndocumento,observacion)
			VALUES(currval(''documentos_ndocumento_seq''),'''||observacion||''')'))
FROM
	obs_documento o,
	aux_args r
WHERE
	r.ndocumento=o.ndocumento;

--19 Carga libro_auxiliar de documento en temporal
DROP TABLE IF EXISTS aux_la_local;
CREATE TEMP TABLE aux_la_local AS
SELECT
	l.ndocumento,
	l.id_cta,
	l.id_centrocosto,
	CASE WHEN l.id_prod_serv IS NOT NULL THEN t.id ELSE l.id_tercero END AS id_tercero,
	l.id_prod_serv,
	l.fecha,
	l.detalle,	
	l.debe,
	l.haber,
	l.saldo,
	l.ndocumento_enlace
FROM
	libro_auxiliar l,
	aux_args r
LEFT OUTER JOIN
	tercero_def t
ON
	r.ndocumento = t.ndocumento
WHERE
	l.ndocumento = r.ndocumento;
			


--33 Inserta en libro_auxiliar
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				libro_auxiliar(
				ndocumento,
				id_cta,
				id_centrocosto,
				id_tercero,
				fecha,
				detalle,	
				debe,
				haber,
				saldo)
			VALUES(
				currval(''documentos_ndocumento_seq''),
				'||id_cta||',
				'||COALESCE(CAST(id_centrocostor AS character(11)),'NULL')||',
				'||COALESCE(CAST(idr AS character(11)),'NULL')||',
				'''||fecha||''',
				'''||detalle||''',
				'||debe||',
				'||haber||',
				999999999)'))
FROM
	(SELECT
		co.id_cta,
		foo.id_centrocosto,
		foo.id_tercero,
		foo.fecha,
		foo.detalle,
		foo.debe,
		foo.haber		
	FROM
		cuentas c,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id_cta,char_cta FROM cuentas') AS co(id_cta int8,char_cta character(10)),
		(SELECT
			l.ndocumento,
			l.id_cta,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle,
			SUM(l.debe) AS debe,
			SUM(l.haber) AS haber
		FROM
			aux_la_local l
		WHERE
			l.debe != 0
		GROUP BY
			l.ndocumento,
			l.id_cta,
			l.id_tercero,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle
		UNION
		SELECT
			l.ndocumento,
			l.id_cta,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle,
			SUM(l.debe) AS debe,
			SUM(l.haber) AS haber
		FROM
			aux_la_local l
		WHERE
			l.haber != 0
		GROUP BY
			l.ndocumento,
			l.id_cta,
			l.id_tercero,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle) AS foo
	WHERE
		foo.id_cta=c.id_cta AND
		c.char_cta=co.char_cta) AS l
LEFT OUTER JOIN
	(SELECT
		g.id,
		gr.id AS idr
	FROM
		general g,
		(SELECT
			id,
			id_char
		FROM
			dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))) as gr
	WHERE
		gr.id_char=g.id_char) AS g
ON
	g.id=l.id_tercero
LEFT OUTER JOIN
	(SELECT DISTINCT
		l.id_centrocosto AS id_centrocostol,
		ccr.id_centrocosto AS id_centrocostor
	FROM
		aux_la_local l,
		centrocosto c,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id_centrocosto,codigo FROM centrocosto') AS ccr(id_centrocosto INTEGER,codigo CHARACTER(4))
	WHERE
		l.id_centrocosto = c.id_centrocosto AND
		c.codigo = ccr.codigo) AS cc
ON
	cc.id_centrocostol = l.id_centrocosto;


--34 Carga libro_auxiliar_niifs de documento en temporal
DROP TABLE IF EXISTS aux_la_local_niifs;
CREATE TEMP TABLE aux_la_local_niifs AS
SELECT
	l.ndocumento,
	l.id_cta,
	l.id_centrocosto,
	CASE WHEN l.id_prod_serv IS NOT NULL THEN t.id ELSE l.id_tercero END AS id_tercero,
	l.id_prod_serv,
	l.fecha,
	l.detalle,	
	l.debe,
	l.haber,
	l.saldo,
	l.ndocumento_enlace
FROM
	libro_auxiliar_niifs l,
	aux_args r
LEFT OUTER JOIN
	tercero_def t
ON
	r.ndocumento = t.ndocumento
WHERE
	l.ndocumento = r.ndocumento;


--35 Inserta en libro_auxiliar_niifs
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				libro_auxiliar_niifs(
				ndocumento,
				id_cta,
				id_centrocosto,
				id_tercero,
				fecha,
				detalle,	
				debe,
				haber,
				saldo)
			VALUES(
				currval(''documentos_ndocumento_seq''),
				'||id_cta||',
				'||COALESCE(CAST(id_centrocostor AS character(11)),'NULL')||',
				'||COALESCE(CAST(idr AS character(11)),'NULL')||',
				'''||fecha||''',
				'''||detalle||''',
				'||debe||',
				'||haber||',
				999999999)'))
FROM
	(SELECT
		co.id_cta,
		foo.id_centrocosto,
		foo.id_tercero,
		foo.fecha,
		foo.detalle,
		foo.debe,
		foo.haber		
	FROM
		cuentas c,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id_cta,char_cta FROM cuentas') AS co(id_cta int8,char_cta character(10)),
		(SELECT
			l.ndocumento,
			l.id_cta,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle,
			SUM(l.debe) AS debe,
			SUM(l.haber) AS haber
		FROM
			aux_la_local_niifs l
		WHERE
			l.debe != 0
		GROUP BY
			l.ndocumento,
			l.id_cta,
			l.id_tercero,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle
		UNION
		SELECT
			l.ndocumento,
			l.id_cta,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle,
			SUM(l.debe) AS debe,
			SUM(l.haber) AS haber
		FROM
			aux_la_local_niifs l
		WHERE
			l.haber != 0
		GROUP BY
			l.ndocumento,
			l.id_cta,
			l.id_tercero,
			l.id_centrocosto,
			l.id_tercero,
			l.fecha,
			l.detalle) AS foo
	WHERE
		foo.id_cta=c.id_cta AND
		c.char_cta=co.char_cta) AS l
LEFT OUTER JOIN
	(SELECT
		g.id,
		gr.id AS idr
	FROM
		general g,
		(SELECT
			id,
			id_char
		FROM
			dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))) as gr
	WHERE
		gr.id_char=g.id_char) AS g
ON
	g.id=l.id_tercero
LEFT OUTER JOIN
	(SELECT DISTINCT
		l.id_centrocosto AS id_centrocostol,
		ccr.id_centrocosto AS id_centrocostor
	FROM
		aux_la_local_niifs l,
		centrocosto c,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id_centrocosto,codigo FROM centrocosto') AS ccr(id_centrocosto INTEGER,codigo CHARACTER(4))
	WHERE
		l.id_centrocosto = c.id_centrocosto AND
		c.codigo = ccr.codigo) AS cc
ON
	cc.id_centrocostol = l.id_centrocosto;


--36 Inserta en cartera
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				cartera(
				nfactura,
				idtercero,
				dcredito,
				ncomprobante,
				neto_factura,
				total_factura,
				abono_comprobante,
				pdcto_comprobante,
				dcto_comprobante,
				movimiento,
				id_cta,
				pdcto2_comprobante,
				pdcto3_comprobante,
				cargo_comprobante)
			VALUES(
				currval(''documentos_ndocumento_seq''),
				'||gr.id||',
				'||dcredito||',
				'||COALESCE(CAST(ncomprobante AS character(10)),'NULL')||',
				'||neto_factura||',
				'||total_factura||',
				'||abono_comprobante||',
				'||pdcto_comprobante||',
				'||dcto_comprobante||',
				'||COALESCE(movimiento,'f')||',
				'||cur.id_cta||',
				'||pdcto2_comprobante||',
				'||pdcto3_comprobante||',
				'||cargo_comprobante||')'))
FROM
	aux_args r,
	cartera c,
	general gl,
	cuentas cl,
	dblink((SELECT cnx FROM remote_cnx),'SELECT id_cta,char_cta FROM cuentas') AS cur(id_cta int8,char_cta character(10)),
	dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))
WHERE
	r.ndocumento=c.nfactura AND
	c.id_cta=cl.id_cta AND
	cl.char_cta=cur.char_cta AND
	gl.id_char=gr.id_char AND
	gl.id=c.idtercero;

--37 Inserta en tercero_def
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				tercero_def(ndocumento,id,id_direccion,id_telefono)
			 VALUES(
				currval(''documentos_ndocumento_seq''),
				'||id||',
				'||COALESCE(id_direccion::character(10),'NULL')||',
				'||COALESCE(id_telefono::character(10),'NULL')||')'))
FROM
	(SELECT
		gr.id,
		dr.id_direccion,
		tr.id_telefono
	FROM	
		aux_args a,
		tercero_def t,
		general gl,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))
	LEFT OUTER JOIN
		dblink((SELECT cnx FROM remote_cnx),
			'SELECT
				dir.id,
				dir.id_direccion
			FROM
				ngeneral_ealmacen n,
				general g,
				direcciones dir,
				(SELECT 
					id,
					MAX(id_direccion) AS id_direccion
				FROM
					direcciones
				GROUP BY
					id) AS foo 
			WHERE
				dir.id_direccion = foo.id_direccion AND
				n.id_char = g.id_char AND
				g.id = dir.id') AS dr(id BIGINT,
									id_direccion BIGINT)
	ON
		gr.id = dr.id
	LEFT OUTER JOIN
		dblink((SELECT cnx FROM remote_cnx),
			'SELECT
				tel.id,
				tel.id_telefono
			FROM
				general g,
				ngeneral_ealmacen n,
				telefonos tel,
				(SELECT 
					id,
					MAX(id_telefono) AS id_telefono
				FROM
					telefonos
				GROUP BY
					id) AS foo 
			WHERE
				tel.id_telefono = foo.id_telefono AND
				n.id_char = g.id_char AND
				g.id = tel.id') AS tr(id BIGINT,
									id_telefono BIGINT)
	ON
		gr.id = tr.id
	WHERE
		a.ndocumento = t.ndocumento AND
		t.id = gl.id AND
		gl.id_char = gr.id_char) AS foo;

-- 38 Inserta nuevos tipos de modificacion
DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				tipo_modificacion(id_tipo_modificacion,descripcion)
			 VALUES(
				'||id_tipo_modificacion||',
				'''||descripcion||''')'))
FROM
	(SELECT
		id_tipo_modificacion,
		descripcion
	FROM
		tipo_modificacion
	EXCEPT
	SELECT
		id_tipo_modificacion,
		descripcion
	FROM
		dblink((SELECT cnx FROM remote_cnx),'SELECT id_tipo_modificacion,descripcion FROM tipo_modificacion') AS gr(id_tipo_modificacion int8,descripcion CHARACTER VARYING(20))) AS foo;

-- 39 Inserta en registro modificacion

DROP TABLE IF EXISTS cnx_remote;
CREATE TEMP TABLE cnx_remote AS 
SELECT 
	(SELECT
		dblink_exec((SELECT cnx FROM remote_cnx),
			'INSERT INTO
				registro_modificacion(ndocumento,codigo_tipo,numero,fecha,id_usuario,id_tipo_modificacion)
			 VALUES(
				currval(''documentos_ndocumento_seq''),
				'''||codigo_tipo||''',
				'''||numero||''',
				'''||COALESCE(fecha,'1900-01-01')||''',
				'||COALESCE(id_usuario::character(10),'NULL')||',
				'||COALESCE(id_tipo_modificacion::character(10),'NULL')||')'))
FROM
	(SELECT
		rm.codigo_tipo,
		rm.numero,
		rm.fecha,
		gr.id AS id_usuario,
		rm.id_tipo_modificacion
	FROM
		registro_modificacion rm,
		aux_args a,
		general g,
		dblink((SELECT cnx FROM remote_cnx),'SELECT id,g.id_char FROM general g, ngeneral_ealmacen n WHERE g.id_char = n.id_char') AS gr(id int8,id_char character(15))
	WHERE
		rm.ndocumento = a.ndocumento AND
		rm.id_usuario = g.id AND
		g.id_char = gr.id_char) AS foo;