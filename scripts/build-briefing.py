# Genera briefing.html (12 páginas A4) en el estilo editorial del briefing de Swingder.
N=12
def page(i, section, body, dark=False):
    return f'''<section class="page {'dark' if dark else ''}">
<header><b>Finanzas</b><span>{section}</span></header>
<div class="body">{body}</div>
<footer><span>BRIEFING DE PRODUCTO &nbsp;/&nbsp; NOV 2026</span><span>{i:02d} / {N}</span></footer></section>'''
def steps(items):
    return ''.join(f'<div class="step"><i>{n:02d}</i><div><h3>{t}</h3><p>{d}</p></div></div>' for n,(t,d) in enumerate(items,1))
def note(*l): return '<p class="note">'+'<br>'.join(l)+'</p>'
def title(a,b,sub): return f'<h1>{a}<br>{b}</h1><p class="sub">{sub}</p>'

P=[]
# 1 portada
P.append(f'''<section class="page cover"><header><b>Finanzas</b><span>LA IDEA · LA EXPERIENCIA · EL PRODUCTO</span></header>
<div class="body"><p class="kicker">FINANZAS PERSONALES. EN LOCAL. EN TU MAC.</p>
<h1 class="big">Tu mes, a la vista.<br>Tus datos, en casa.</h1>
<p class="lead">Sabe cuánto puedes gastar hoy.<br>Entiende adónde va tu dinero.</p>
<div class="logo"><img src="icon.png"></div></div>
<div class="coverfoot"><p>La app nativa de macOS que reúne gastos, deudas,<br>inversiones y planes sin enviar nada fuera.</p><span>20.11.2026</span></div>
<footer><span>BRIEFING DE PRODUCTO &nbsp;/&nbsp; NOV 2026</span><span>01 / {N}</span></footer></section>''')
# 2
P.append(page(2,'01 / UNA APP PRIVADA. MÁS CLARIDAD.',title('Las cuentas,','sin la hoja de cálculo.','Finanzas convierte extractos y apuntes sueltos en una lectura clara del mes y del futuro.')+
steps([('Saber cuánto puedes gastar','Para quien quiere una cifra diaria honesta: lo disponible hasta fin de mes, el ritmo y la previsión.'),
('Entender de dónde viene todo','Para quien importa los extractos del banco, categoriza, revisa duplicados y separa lo propio de lo ajeno.'),
('Planificar con calma','Para quien tiene préstamos, metas, inversiones y quiere comparar escenarios sin prometer nada.')])+
'<div class="callout"><h2>Sin cuenta. Sin servidor. Sin envíos.</h2><p>Los datos viven en el Mac. La única conexión, opcional, consulta cotizaciones públicas a Yahoo Finance sin enviar posiciones, importes ni movimientos.</p></div>'))
# 3 resumen
P.append(page(3,'02 / EL RESUMEN',title('Hoy, cuánto.','Este mes, cómo vas.','La pantalla principal responde primero a una pregunta: ¿cuánto puedo gastar sin pasarme?')+
'''<figure class="shot" style="width:182mm"><img src="c_resumen.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure><div class="three"><div><h2>Tu mes, comparado</h2><p>El mes en curso frente al mismo tramo del anterior, con la parte de los ingresos ya gastada y un gráfico de «marea» del mes.</p></div>
<div><h2>Presupuestos con ritmo</h2><p>Cada barra marca cuánto del mes ha pasado; arrastre del saldo no gastado y aviso al 80 %.</p></div><div><h2>Patrimonio e ideas</h2><p>Patrimonio neto con tu saldo inicial, avisos automáticos (insights) y una curiosidad semanal sobre tus gastos.</p></div></div>'''+
note('Los importes son de demostración, no datos reales. Los cálculos son estimaciones.','La app no es un bróker y no da consejo financiero.')))
# 4 importar
P.append(page(4,'03 / IMPORTAR EXTRACTOS',title('Del extracto','al movimiento.','Un asistente con vista previa obligatoria: no entra nada que no hayas revisado.')+
'<figure class="shot" style="width:54mm"><img src="c_imp.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure>'+
steps([('Leer el archivo','CSV o XLSX. Detecta el banco, las cabeceras y las columnas; el mapeo se recuerda.'),
('Normalizar y categorizar','Comercios conocidos, reglas propias y aprendizaje de tus correcciones. Se conserva siempre la descripción bancaria original.'),
('Detectar duplicados y traspasos','Huella SHA-256 para no importar dos veces; palabras clave, titular, recargas de Revolut y emparejamiento de importes opuestos.'),
('Revisar y confirmar','Vista previa, revisión de categorías y resultado final. El extracto nunca se sube ni se guarda.')])+
note('Los extractos se procesan en local. Los duplicados nunca se importan en silencio.','Tus cuentas y tu nombre en los traspasos se configuran en Ajustes; de cada cuenta solo se guardan los cuatro últimos dígitos.')))
# 5 movimientos
P.append(page(5,'04 / MOVIMIENTOS',title('Cada euro,','con su contexto.','Buscar, corregir y organizar sin perder el dato original.')+
'<figure class="shot" style="width:112mm"><img src="c_mov.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure><div class="three"><div><h2>Buscar</h2><p>Sobre todo el histórico, por texto o por importe, y filtros por tipo y mes.</p></div><div><h2>Editar en bloque</h2><p>Seleccionar varios movimientos y cambiar categoría, etiquetas o borrarlos.</p></div><div><h2>Afinar</h2><p>Etiquetas, movimientos divididos y mes de imputación distinto a la fecha.</p></div></div>'+
steps([('Divisas','Movimientos en moneda extranjera con tipo de cambio manual.'),
('Reglas propias','Reglas de comercio avanzadas y aprendizaje de lo que corriges.'),
('Seguridad al editar','Los borrados piden confirmación; si guardar falla, el cambio se revierte y se avisa.')])+
note('Los traspasos propios no cuentan como ingreso ni gasto (isInternalTransfer).')))
# 6 deudas
P.append(page(6,'05 / GASTOS FIJOS Y DEUDAS',title('Lo que ya sabes que','vendrá. Y cuándo acaba.','Pagos recurrentes, préstamos y tarjetas en un solo lugar.')+
'<div class="row2"><figure class="shot" style="width:88mm"><img src="c_prest.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure><figure class="shot" style="width:88mm"><img src="c_fijos.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure></div>'+
steps([('Detectar lo recurrente','Pagos periódicos detectados automáticamente y vista de suscripciones.'),
('Préstamos','Cuadro de amortización, pagos ordinarios y extraordinarios, y estimación de fin de deuda.'),
('Tarjetas de crédito','Analítica de tarjetas aparte del gasto del día a día.')])+
note('Reintentar un pago tras un fallo de guardado no duplica su efecto: el pago se revierte y se comprueba con pruebas.')))
# 7 inversiones
P.append(page(7,'06 / INVERSIONES',title('Lo que inviertes','no es lo que gastas.','Las inversiones viven aparte del efectivo gastable.')+
'<figure class="shot" style="width:98mm"><img src="c_inv.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure>'+
steps([('Posiciones y operaciones','Libro de posiciones, importación de extractos de inversión y cripto.'),
('Precios a tu manera','Precios manuales o cierre diario opcional con el símbolo de Yahoo Finance que configures por posición.'),
('Aportado y ganancia','Barra de aportación frente a ganancia y peso de cada posición en la cartera.')])+
'<div class="callout"><h2>Las inversiones no se mezclan con el efectivo.</h2><p>Los cierres usan días UTC completos; si falla la red se conservan los valores anteriores. No hay mapeo automático de metales ni productos.</p></div>'))
# 8 planificación (oscura)
P.append(page(8,'07 / PLANIFICACIÓN',title('Decidir con','perspectiva.','Cinco áreas para pensar en el futuro con supuestos explícitos y editables.')+
'<div class="two2"><div><i>01</i><h2>Metas y ahorro</h2><p>Aportaciones, fondo de emergencia y reparto entre metas.</p></div><div><i>02</i><h2>Oportunidades</h2><p>Señales de gasto con seguimiento a 30 días; no son prueba de despilfarro.</p></div>'
'<div><i>03</i><h2>Planes de deuda</h2><p>Bola de nieve, avalancha o híbrido con el mismo presupuesto mensual.</p></div><div><i>04</i><h2>Ingresos</h2><p>Concentración por pagador y plantillas de negociación salarial.</p></div></div>'
'<figure class="shot" style="width:100mm;margin-top:3mm;margin-bottom:2mm"><img src="c_ind.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure>'
'<div class="flow"><span>Supuestos</span><em>→</em><span>Escenarios</span><em>→</em><span>Decisión tuya</span></div>'
'<div class="priv"><h3>Independencia financiera</h3><p>Escenarios editables, interés bancario con TAE/TIN, topes y comisiones. El ahorro de emergencia nunca cuenta como capital invertido.</p></div>'+
note('Todo son estimaciones con supuestos visibles. No hay promesas de rentabilidad ni asesoramiento.'),dark=True))
# 9 sistema
P.append(page(9,'08 / ALREDEDOR DEL MAC',title('Siempre a mano.','Sin abrir la ventana.','La app se integra con macOS para que lo importante esté donde ya miras.')+
steps([('Barra de menús','La cifra diaria visible de un vistazo, leída del mismo almacén local.'),
('Atajos de Siri','Consultar «seguro para gastar hoy» o añadir un gasto sin abrir la app.'),
('Touch Bar nativa','Controles de AppKit contextuales por sección, formularios con Guardar y Cancelar, y personalizable.'),
('Avisos e informes','Notificaciones locales sin importes (presupuesto al 80 %, próximos pagos de préstamos y suscripciones, recordatorios), informe PDF mensual o anual y exportación a Excel.'),
('A tu medida','Español o inglés, modo claro, oscuro o del sistema (el icono del Dock se adapta), ⌘N para añadir un movimiento, guía de bienvenida, resumen hablado y respeto a Reducir movimiento.')])+
'<figure class="shot" style="width:62mm;margin-top:2mm"><img src="c_aj1.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure>'))
# 10 seguridad
P.append(page(10,'09 / SEGURIDAD Y CONTROL',title('Tus datos,','tus reglas.','Privacidad por diseño y copias para no perder nada.')+
steps([('Bloqueo y modo privacidad','Touch ID o contraseña opcionales: al abrir, tras 1, 5 o 15 minutos fuera y al bloquear la pantalla. Un modo oculta los importes.'),
('Copias de seguridad','JSON rotatorio (semanal por defecto) en la carpeta que elijas. Restaurar combina o reemplaza, siempre con copia previa.'),
('Migraciones seguras','Instantánea del almacén antes de cualquier cambio de datos. Una copia dañada se rechaza antes de tocar nada; si una restauración falla y no se pueden recuperar los datos anteriores, queda registrado en el diagnóstico.'),
('Tus datos, portables','Exportar todo en JSON, Excel o PDF; exportar e importar ajustes; borrar todos los datos en local (con copia de seguridad previa). Registro de errores redactado, solo en el Mac.')])+
'<figure class="shot" style="width:76mm;margin-top:2mm"><img src="c_aj2.png"><figcaption>Captura real de la app · datos de demostración</figcaption></figure>'
+'<div class="callout"><h2>El control permanece en el usuario.</h2><p>Los datos son locales; el sandbox de macOS limita la app a su red cliente y a los archivos que eliges.</p></div>'))
# 11 técnico
P.append(page(11,'10 / BAJO EL CAPÓ',title('Nativa de','principio a fin.','SwiftUI, SwiftData y una lógica separada de la interfaz que se prueba sola.')+
'''<table class="t"><tr><th>Capa</th><th>Contenido</th></tr>
<tr><td>Models</td><td>12 modelos SwiftData y tipos de importación</td></tr>
<tr><td>Services</td><td>Analytics · Import · Investments · Planning · Backup · Export · Report · Security</td></tr>
<tr><td>Utilities</td><td>Moneda, fechas, localización, huellas</td></tr>
<tr><td>Views / Components</td><td>SwiftUI sin lógica de negocio; Touch Bar con AppKit</td></tr>
<tr><td>Tests</td><td>352 pruebas en 66 suites (Swift Testing)</td></tr></table>
<div class="kpis"><div><b>~25.400</b><span>líneas de Swift</span></div><div><b>macOS 26+</b><span>plataforma</span></div><div><b>ES · EN</b><span>idiomas</span></div></div>
<div class="callout soft"><small>FLUJO DE TRABAJO</small><h2>build.sh → swift test → install.sh</h2><p>Cada cambio se compila, se prueba y se instala en /Applications; la app debe reabrirse para verlo.</p></div>'''+
note('Dependencia externa única: CoreXLSX. Proyecto generado con XcodeGen. Firma ad hoc, solo para uso propio.')))
# 12 alcance
P.append(page(12,'11 / ALCANCE ACTUAL Y SIGUIENTE PASO',title('La app funciona.','Los detalles, por pulir.','Estado del producto a 20 de noviembre de 2026.')+
'''<div class="state"><small>DISPONIBLE EN LOCAL</small><h2>Gestionar el dinero</h2><p>Resumen, movimientos, importación, gastos fijos, préstamos, inversiones, planificación, informes, Atajos, barra de menús, Touch Bar y copias.</p></div>
<div class="state"><small>CERRADO EN ESTA REVISIÓN</small><h2>Errores de guardado y plurales</h2><p>Los guardados revierten y avisan si fallan, y una recuperación fallida tras restaurar queda en el diagnóstico. Los plurales en español tienen variante singular («1 día», «1 mes»). La cabecera de Movimientos ya se compacta en ventanas bajas.</p></div>
<div class="state"><small>PENDIENTE DE VALIDAR</small><h2>Accesibilidad y textos en pantalla</h2><p>Revisión en modo claro y con Reducir movimiento, y ver en la interfaz los textos singulares nuevos (están probados por lógica, no vistos en pantalla).</p></div>
<div class="state"><small>SIN VERIFICAR EN REAL</small><h2>Servicios del sistema</h2><p>Notificaciones, Touch ID, actualización de cotizaciones y PDF exportado no se han comprobado en un entorno real.</p></div>
<h1 class="closing">Un mes más.<br>Una cuenta clara.</h1>'''+
note('Base documental: README, CLAUDE.md, design.md y revisión del 23-10-2026. Estructura editorial inspirada en el briefing de Swingder.'),))
css='''
@page{size:210mm 297mm;margin:0}*{box-sizing:border-box;margin:0}
body{font-family:"Helvetica Neue",Arial,sans-serif;color:#0a2540}
.page{width:210mm;height:297mm;padding:14mm 14mm 10mm;position:relative;page-break-after:always;overflow:hidden;background:#fff;display:flex;flex-direction:column}
.page header{display:flex;gap:56mm;align-items:baseline;border-bottom:.3mm solid #e3e6ea;padding-bottom:6mm}
header b{font-size:19pt;font-weight:700;color:#0a2540}header span{font-size:7pt;font-weight:700;letter-spacing:.04em;color:#6b7785}
.body{flex:1;padding-top:12mm}footer{display:flex;justify-content:space-between;font-size:6.5pt;color:#6b7785;padding-top:4mm}
h1{font-family:"Arial Black","Helvetica Neue",Arial,sans-serif;font-weight:900;font-size:33pt;line-height:1.1;color:#0a2540}
.sub{margin-top:7mm;font-size:11pt;color:#5c6875;margin-bottom:10mm}
.step{display:flex;gap:9mm;margin:8mm 0}.step i{font-style:normal;font-size:21pt;font-weight:700;color:#0a6cff;width:14mm}
h3{font-size:14pt;color:#0a2540}.step p{font-size:9.5pt;color:#5c6875;margin-top:2mm;line-height:1.45}
.callout{background:#e8eef7;border-radius:5mm;padding:7mm;margin-top:8mm}.callout h2{font-size:14pt;color:#0a6cff}.callout p{font-size:9pt;color:#5c6875;margin-top:2mm;line-height:1.45}
.callout.soft small,.state small,.hero small{font-size:6.5pt;font-weight:700;letter-spacing:.06em}
.tag{display:inline-block;background:#e8eef7;color:#0a6cff;font-size:7pt;font-weight:700;padding:2.4mm 4mm;border-radius:5mm;margin-bottom:6mm;letter-spacing:.04em}
.hero{background:#0a2540;color:#fff;border-radius:6mm;padding:8mm;margin-bottom:8mm}.hero small{color:#9fb4d3}
.hero .row{display:flex;justify-content:space-between;margin:4mm 0}.hero .n{font-size:38pt;display:block}.hero span{font-size:9pt;color:#c5d3e6}
.mini{text-align:right}.mini b{display:block;font-size:13pt;margin-bottom:2mm}
.bar{height:2.2mm;background:#1f3f66;border-radius:2mm;margin:3mm 0 2mm}.bar i{display:block;height:100%;background:#fff;border-radius:2mm}
.two,.three{display:flex;gap:8mm;margin:6mm 0}.two>div,.three>div{flex:1}.two h2,.three h2{font-size:13pt;color:#0a6cff}.two p,.three p{font-size:9pt;color:#5c6875;margin-top:2mm;line-height:1.45}
.note{font-size:7pt;color:#6b7785;line-height:1.45;position:absolute;left:14mm;bottom:17mm}
.alloc{display:flex;height:11mm;border-radius:3mm;overflow:hidden;margin-bottom:4mm}.alloc i{font-style:normal;color:#fff;font-size:7pt;font-weight:700;padding:3.4mm 3mm}
.t{width:100%;border-collapse:collapse;font-size:9pt;margin-bottom:6mm}.t th{text-align:left;color:#0a6cff;font-size:7pt;letter-spacing:.05em;padding:2mm 0;border-bottom:.3mm solid #0a2540}.t td{padding:3mm 0;border-bottom:.2mm solid #e3e6ea;color:#5c6875}.t td:first-child{font-weight:700;color:#0a2540;width:36mm}
.kpis{display:flex;gap:6mm;margin:6mm 0}.kpis div{flex:1;background:#f2f1ee;border-radius:4mm;padding:5mm}.kpis b{font-size:15pt;display:block}.kpis span{font-size:8pt;color:#5c6875}
.state{border-top:.3mm solid #e3e6ea;padding:5mm 0}.state small{color:#0a6cff}.state h2{font-size:14pt;margin:1.5mm 0}.state p{font-size:9pt;color:#5c6875;line-height:1.4}
.closing{font-size:23pt;color:#0a6cff;margin-top:7mm}
.dark{background:#0a2540;color:#fff}.dark header{border-color:#355a85}.dark header b,.dark h1,.dark h2{color:#fff}.dark header span,.dark footer,.dark .sub,.dark p,.dark .note{color:#a9bdd8}
.two2{display:grid;grid-template-columns:1fr 1fr;gap:9mm;margin-top:2mm}.two2>div{border-top:.5mm solid #7fb0ff;padding-top:5mm}.two2 i{font-style:normal;font-size:20pt;font-weight:700;color:#7fb0ff}.two2 h2{font-size:14pt;margin:2mm 0}.two2 p{font-size:9pt;line-height:1.45}
.flow{display:flex;align-items:center;gap:6mm;margin:9mm 0 6mm}.flow span{background:#0a6cff;color:#fff;border-radius:6mm;padding:4mm 6mm;font-weight:700;font-size:10pt}.flow em{color:#7fb0ff;font-style:normal;font-size:16pt}
.priv h3{color:#fff;margin-bottom:2mm}.priv p{font-size:9pt}
.cover{background:#0a2540;color:#fff}.cover header{border-color:#fff}.cover header b,.cover h1{color:#fff}.cover header span{color:#c5d3e6}
.kicker{font-size:8pt;font-weight:700;letter-spacing:.05em;color:#7fb0ff;margin-bottom:12mm}.big{font-size:40pt}.lead{margin-top:10mm;font-size:15pt;line-height:1.4;color:#c5d3e6}
.logo{text-align:center;margin-top:20mm}.logo img{width:62mm}.coverfoot{display:flex;justify-content:space-between;align-items:flex-end;border-top:.3mm solid #fff;padding-top:6mm;font-size:12pt;line-height:1.4}.coverfoot span{font-size:9pt;color:#c5d3e6}
.cover footer{color:#9fb4d3}.cover .body{padding-top:14mm}
'''
css+='''
h1{font-size:36pt}.big{font-size:44pt}.sub{font-size:13pt;margin-bottom:12mm}
.step{margin:11mm 0}.step i{font-size:25pt}h3{font-size:17pt}.step p{font-size:11.5pt}
.callout{padding:9mm}.callout h2,.two h2,.three h2,.two2 h2,.state h2{font-size:16pt}.callout p,.two p,.three p,.two2 p,.state p,.priv p{font-size:11pt}
.hero .n{font-size:46pt}.hero span{font-size:11pt}.mini b{font-size:16pt}.hero small,.callout.soft small,.state small{font-size:7.5pt}
.tag{font-size:8pt}.note{font-size:8pt}.t{font-size:11pt}.t th{font-size:8pt}.kpis b{font-size:18pt}.kpis span{font-size:9.5pt}
.alloc{height:14mm}.alloc i{font-size:9pt;padding:4.5mm 3mm}.closing{font-size:28pt}.lead{font-size:17pt}.coverfoot{font-size:13pt}
header span{font-size:8pt}footer{font-size:7.5pt}.flow span{font-size:12pt}.priv h3{font-size:16pt}.state{padding:4mm 0}
'''
css+='''
.shot{margin:0 0 6mm;border:.3mm solid #d6dde6;border-radius:3mm;overflow:hidden;background:#fff}.shot img{display:block;width:100%}
.shot figcaption{font-size:7pt;color:#6b7785;padding:2mm 4mm;background:#f2f1ee}
'''
css+='.flow{margin:6mm 0 4mm}'
css+='.row2{display:flex;gap:6mm;align-items:flex-start}.row2 .shot{margin-bottom:4mm}.compact .step{margin:5mm 0}.compact .callout{margin-top:5mm;padding:6mm}.compact .sub{margin-bottom:6mm}'
P=[p.replace('<section class="page ','<section class="page compact ',1) if k in (5,8,9) else p for k,p in enumerate(P)]
open('briefing.html','w').write(f'<!doctype html><meta charset="utf-8"><title>Finanzas — Briefing de producto</title><style>{css}</style>'+''.join(P))
