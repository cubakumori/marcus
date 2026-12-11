# Guía de Marcus

Bienvenido. Este documento es a la vez el manual y una demo en vivo:
pulsa ⌘⇧P para verlo renderizado al lado, y ⌘⇧O para navegarlo desde el
esquema. El menú Ayuda abre directamente sus secciones principales
(Sintaxis Markdown, Tablas, Imágenes, Atajos de teclado, Exportar y
compartir). Se abre en solo lectura — tus archivos nunca se tocan.

## Lo esencial

Marcus es una herramienta primaria para texto, optimizada para
Markdown. Abre, edita y guarda archivos Markdown planos (`.md`) y texto
plano (`.txt`) — y, si activas «Abrir cualquier archivo de texto» en
Ajustes, cualquier otro formato de texto (HTML, CSS, logs, archivos de
configuración…) *como texto*: sin resaltado, sin vista previa, sin
fingir. El tipo sigue al archivo — un `.txt` se guarda como `.txt` —,
los documentos nuevos son Markdown y el panel de guardado permite
elegir el formato. La barra de recuento y, para archivos no-Markdown,
el subtítulo de la ventana dicen siempre qué estás editando. Nada se
importa, indexa ni convierte: el archivo en disco es la única verdad.
Los archivos se leen como UTF-8 (UTF-16/32 con marca de orden de bytes,
y codificaciones antiguas cuando la conversión no pierde nada) y se
guardan siempre como UTF-8 sin BOM; los fines de línea del archivo (LF,
CRLF o CR) se conservan. Los datos binarios se rechazan en vez de
abrirse como basura.
El autoguardado, las versiones y la restauración de sesión funcionan
como en cualquier app nativa del Mac; cada ventana vuelve con su vista
previa y su esquema como los dejaste. Si otra app cambia el archivo
abierto, Marcus lo recarga sin más cuando no tienes cambios sin guardar,
y te pregunta si los tienes. Si abres un archivo que iCloud Drive (u otro
servicio en la nube) aún no ha descargado al disco, Marcus muestra
«Descargando de iCloud…» y lo abre en cuanto llega, en vez de quedarse
callado mientras tanto.

## Markdown, con ejemplos

### Énfasis

El texto puede ir en **negrita**, *cursiva*, ~~tachado~~ o `código en
línea`.

Con texto seleccionado, teclear `*`, `_`, `` ` ``, `~` o `[` lo envuelve
en vez de sustituirlo (`*texto*`, `[texto]`), y la selección se queda
dentro: `*` dos veces da **negrita**, `~` dos veces da ~~tachado~~.
Los espacios de los bordes de la selección quedan fuera, y una selección
de varias líneas se sustituye como siempre. Funciona también con las
teclas muertas del teclado español: para `~`, Opción+Ñ y luego espacio
(para las dos del tachado, repite el gesto, o Opción+Ñ dos veces y
espacio); **suelta Opción antes del espacio**, porque Opción+Espacio es
un atajo global de otras apps. Para
`` ` ``, la tecla del acento grave y espacio. Es un ajuste («Envolver la
selección al teclear»), activado por defecto.

### Superíndices y subíndices

El menú Formato convierte la selección en caracteres Unicode de super o
subíndice: `2` pasa a `²` (⌃⌘=) o a `₂` (⌃⌘-). Sin selección actúa sobre
la palabra que rodea el caret, así que con el caret dentro de `H2O` el
subíndice da `H₂O`. Aplicado de nuevo sobre texto ya convertido, lo
devuelve a la normalidad.

Son caracteres normales, no marcado: el archivo sigue siendo portable y
se ve igual en GitHub o donde sea. El matiz es el propio límite de
Unicode — solo se convierte lo que *tiene* forma de super o subíndice.
Los dígitos y los signos `+ - = ( )` están completos; las letras solo en
parte (las mayúsculas casi no tienen subíndice, y por eso la `H` y la `O`
de `H₂O` se quedan igual). Lo que no tiene forma se deja tal cual.

### Listas

1. Elemento numerado
2. Otro más
   - viñeta anidada

- [x] Una tarea hecha
- [ ] Una tarea pendiente

### Citas y código

> Una cita ocupa
> las líneas que haga falta.

```swift
let respuesta = 42  // código con fence, con lenguaje
```

### Tablas

| Columna | Alineada |
|:--------|---------:|
| izquierda | derecha |

Para empezar una, Formato → Insertar tabla… (⌥⌘T, también con clic
derecho fuera de una tabla) pregunta filas de datos y columnas e inserta
una tabla vacía ya alineada, en sus propias líneas, con la primera
cabecera seleccionada para escribir encima. Dentro de una tabla, el
tabulador salta a la celda siguiente (y en la última celda añade una fila
nueva), Mayúsculas + tabulador vuelve a la anterior, y la tabla se
realinea a cada salto; fuera de una tabla el tabulador sigue siendo un
tabulador. Si prefieres el tabulador de siempre también en las tablas,
desactívalo en Ajustes.

Si la tabla ya la escribiste como te salió —sin alinear nada—, con el
cursor en cualquiera de sus filas, Formato → Formatear tabla (⌃⌘T, también
con clic derecho) iguala el ancho de cada columna, respeta los dos puntos de
alineación de la segunda fila (`:---`, `:---:`, `---:`), alinea las
celdas según ellos y completa las filas cortas con celdas vacías. Es una
sola operación: ⌘Z la deshace de golpe. Una tabla ya alineada se queda
como está.

Para sacar las tablas a una hoja de cálculo, Formato → Copiar tabla
(también con clic derecho dentro de la tabla) copia una, y Archivo →
Exportar como Excel… las exporta todas; los detalles, en «Exportar y
compartir».

### Enlaces

Un [enlace](https://example.com) se abre con ⌘-clic — el clic normal lo
edita, como corresponde en un editor. Los enlaces e imágenes relativos
se resuelven contra la carpeta del documento.

Para crear uno, Formato → Insertar enlace (⌘K, también con clic
derecho) escribe `[texto](url)` y deja seleccionado lo que falta por
escribir: la `url` si había texto seleccionado, el texto si no lo había o
si lo seleccionado era ya una URL. Si acabas de copiar una URL, la pone
ella sola.

O más corto: selecciona el texto y pega la URL (⌘V): la selección se
convierte en `[texto](url)` en vez de sustituirse. Solo salta con una URL
de verdad (`https://…`, `mailto:…` y similares — no un `example.com` a
secas) y solo sobre una selección de una línea; en cualquier otro caso se
pega como siempre, y ⌘Z deshace el enlace de una vez.

### Imágenes

Para añadir una imagen, Formato → Insertar imagen… (⌘⇧I, también con
clic derecho) te deja elegir una o varias; o cópialas en Finder (⌘C) y
pégalas aquí (⌘V); o arrástralas sobre el texto. Cada una queda como
`![nombre](ruta)`, con la ruta relativa a la carpeta del documento y el
nombre seleccionado para que escribas encima una descripción de verdad —
o, si tenías texto seleccionado, ese texto pasa a ser la descripción. La
imagen se queda donde está: Marcus no copia nada. Un documento nuevo aún
no tiene carpeta, así que Marcus te pide guardarlo antes.

### Permiso de carpeta (versión de la App Store)

A las apps de la Mac App Store, macOS solo les deja leer lo que tú abres:
el documento, pero no las imágenes ni los archivos que tiene al lado. Por
eso, cuando la vista previa no puede leer una imagen, una franja sobre
ella lo dice y ofrece **Permitir…**: se abre un panel ya situado en la
carpeta del documento y basta con pulsar «Permitir». Si las imágenes
están más arriba (`../imagenes/foto.png`), sube en el panel y elige la
carpeta que contiene a las dos.

Marcus recuerda el permiso: vale para todos los documentos de esa carpeta
y de sus subcarpetas, también la próxima vez que los abras, y solo lo usa
mientras tengas abierto alguno. Nunca pregunta al abrir un documento ni
por su cuenta; solo cuando hace falta:

- en la vista previa, con la franja;
- al exportar a HTML, PDF o Word, imprimir o compartir un documento con
  imágenes que no puede leer: puedes permitir la carpeta o seguir sin
  imágenes, y entonces cada una sale como su descripción;
- al hacer ⌘-clic en un enlace a otro archivo de tu disco. Con el
  permiso, lo que es texto se abre en Marcus y lo demás (un PDF, una
  imagen) en su aplicación.

Ajustes → **Olvidar carpetas permitidas** retira todos los permisos de
una vez; Marcus volverá a preguntar cuando necesite uno. Si construyes
Marcus desde el código, nada de esto aparece: fuera de la App Store lee
las imágenes sin preguntar.

---

La línea horizontal de arriba es `---` en su propia línea.

### Front matter YAML

Si la **primera línea del archivo** es exactamente `---`, el bloque
hasta el siguiente `---` se trata como metadatos (el «front matter» de
Jekyll, Hugo u Obsidian): en el editor se atenúa y no se interpreta
como Markdown, y la vista previa, las exportaciones, Copiar como HTML y
el recuento de palabras lo omiten. Marcus no valida el YAML — el bloque
es tuyo. Sin la línea
de cierre no hay bloque: un documento que empieza con una raya
horizontal sigue siendo Markdown normal.

## Atajos de teclado

| Atajo | Acción |
|:------|:-------|
| ⌘⇧P | Mostrar / ocultar la vista previa |
| ⌘⇧O | Mostrar / ocultar el esquema |
| ⌘⇧E | Exportar como HTML (un único archivo autocontenido) |
| ⌥⌘C | Copiar la selección (o el documento entero) como HTML |
| ⌘P | Imprimir, o guardar como PDF paginado |
| ⌘B / ⌘I | Negrita / cursiva sobre la selección |
| ⌃⌘= / ⌃⌘- | Superíndice / subíndice sobre la selección (Unicode) |
| ⌘V sobre una selección | Con una URL en el portapapeles: convierte la selección en enlace |
| ⌘K | Insertar enlace (también con clic derecho) |
| ⌘⇧I | Insertar imagen (también con clic derecho, ⌘V de imágenes copiadas en Finder o arrastrando) |
| ⌥⌘T | Insertar tabla (filas × columnas; también con clic derecho) |
| ⇥ / ⇧⇥ | Dentro de una tabla, celda siguiente / anterior; en la última celda, fila nueva |
| ⌃⌘T | Formatear la tabla donde está el cursor (también con clic derecho) |
| ⌘+ (o ⌘=) / ⌘- | Ampliar / reducir el texto del editor y la vista previa |
| ⌘0 | Volver el zoom del texto al 100 % |
| ⌘: / ⌘; | Panel de ortografía / comprobar documento ahora |
| ⌘, | Ajustes |
| ⌘F | Buscar; ⌥⌘F buscar y reemplazar |
| ⌘⇧H | Esta guía (el menú Ayuda abre directamente sus secciones) |

## Exportar y compartir

Archivo → Exportar como HTML… (⌘⇧E) escribe un único archivo
autocontenido: estilos e imágenes locales dentro, claro u oscuro según
quien lo abra. Archivo → Exportar como PDF… escribe el PDF directamente, sin pasar por
el diálogo de impresión. Como la vista previa, imprimir y el PDF nunca
descargan nada de la red: las imágenes locales van incrustadas y las
remotas se omiten.

Archivo → Exportar como RTF… escribe un documento que Word, Pages y
TextEdit abren con su formato: títulos, negrita y cursiva, listas, código
y enlaces. Sale siempre sobre página clara, sea cual sea tu tema o zoom, y
las imágenes viajan como su descripción (el texto entre los corchetes de
`![…]`).

Archivo → Exportar como Word… escribe un `.docx` con los estilos propios
de Word —Título 1, Título 2…, Cita, Párrafo de lista—, así que el panel
de navegación y una tabla de contenido funcionan. Los enlaces son
hipervínculos de verdad, las imágenes locales van dentro del archivo, las
listas con viñetas, numeradas y de tareas son listas de Word, las tablas
repiten la cabecera al cambiar de página y el código sale monoespaciado
sobre fondo gris. Si el front matter trae `title:`, va a las propiedades
del documento. Como el RTF, sale siempre sobre página clara; los enlaces a
archivos de tu disco se escriben como texto, con la ruta al lado.

Archivo → Exportar como Excel… busca todas las tablas del documento y las
escribe en un solo `.xlsx`, una hoja por tabla, con el nombre del
encabezado que la precede (o «Tabla 1», «Tabla 2»… si no lo hay). Lo abren
también Numbers y Google Sheets. Las celdas van sin la sintaxis de
Markdown, la cabecera en negrita y fija, y las columnas con su alineación.

El panel pregunta cómo leer los **números**, porque `1.234` es mil
doscientos treinta y cuatro para unos y uno coma dos para otros: *coma
decimal* (`1.234,5`), *punto decimal* (`1,234.5`) o *como texto*, que no
convierte nada. Lo que parece un número pero no encaja con lo elegido se
exporta como texto, sin cambiarlo, y Marcus te dice qué celdas fueron.
Fechas, porcentajes, monedas y códigos que empiezan por cero (`08001`) van
siempre como texto.

Para llevarte una sola tabla, Formato → Copiar tabla (también con clic
derecho dentro de la tabla) la deja en el portapapeles lista para pegar:
en celdas en una hoja de cálculo, como tabla en Notas, Mail o Word.

Archivo → Compartir entrega el HTML, PDF, RTF o Word a la hoja de
compartir del sistema — Mail, Mensajes, AirDrop, Notas y lo que tengas —,
con el nombre del documento.

## Ajustes que conviene conocer

- **Vista previa**: panel lateral o ventana completa (Ajustes, ⌘,). En
  panel, la vista previa sigue al cursor del editor por secciones; en
  ventana completa, la barra de título y un ojo discreto arriba a la
  derecha indican que el editor está oculto.
- **Tema del editor**: Sistema, Sepia o Medianoche — también en
  Visualización → Tema. La vista previa sigue el tema.
- **Apariencia**: claro / oscuro / sistema, en Visualización → Apariencia.
- **Comprobar la ortografía al escribir**: activado por defecto — el
  subrayado rojo del sistema, en el idioma del texto; nunca se corrige
  nada a tus espaldas (las comillas tipográficas y la autocorrección
  siguen apagadas: corrompen el Markdown). Desactívalo en Ajustes o en
  Edición → Ortografía y gramática, donde también están el panel de
  ortografía (⌘:) y Comprobar documento ahora (⌘;).
- **Idioma de la ortografía**: «Sistema» por defecto — normalmente el
  «Automático por idioma» de macOS, que adivina el idioma párrafo a
  párrafo y puede equivocarse con una línea corta llena de símbolos (un
  encabezado como `# idyoma & ortografia` pasa por húngaro y queda sin
  marcar). Elige un idioma fijo en Ajustes y Marcus lo comprueba todo en
  él, sin tocar el ajuste del sistema ni las demás apps.
- **Tabulador entre celdas de tabla**: activado por defecto; apágalo si
  quieres que el tabulador inserte un tabulador también dentro de las
  tablas.
- **Envolver la selección al teclear**: activado por defecto; con texto
  seleccionado, `*`, `_`, `` ` ``, `~` y `[` lo envuelven en vez de
  sustituirlo. Apágalo si prefieres que esas teclas se comporten como
  cualquier otra.
- **Continuar listas al pulsar ⏎**: desactivado por defecto; actívalo en
  Ajustes y ⏎ continuará tus listas (un elemento vacío cierra la lista).
- **Abrir documentos en pestañas**: desactivado por defecto; actívalo en
  Ajustes y los documentos se abrirán como pestañas de una única ventana
  en vez de ventanas sueltas.
- **Abrir cualquier archivo de texto**: desactivado por defecto;
  actívalo en Ajustes y el panel de abrir admitirá cualquier formato de
  texto — editado como texto plano honesto, guardado como lo que ya
  era e impreso (⌘P) como texto monoespaciado, con las líneas largas
  partidas al borde de la página. Los formatos que nunca son texto (imágenes, audio, archivos
  comprimidos…) se siguen rechazando. Si abres un archivo de texto con
  el ajuste apagado —por ejemplo, desde Finder con «Abrir con» →
  Marcus—, Marcus pasa al frente y te ofrece «Activar y abrir».
- **Recuento de palabras**: Visualización → Mostrar recuento de
  palabras. La barra dice además el formato del documento.
- **Olvidar carpetas permitidas** (solo en la versión de la App Store):
  retira los permisos de carpeta que hayas dado para ver imágenes y
  seguir enlaces. Está explicado en «Permiso de carpeta».

## Hazlo tuyo (funciones del sistema)

- **Idioma**: Marcus sigue el idioma del sistema (inglés/español). Para
  cambiarlo solo en Marcus: Ajustes del Sistema → General → Idioma y
  región → Aplicaciones → «+».
- **Servicios**: en cualquier app, selecciona texto y clic derecho →
  Servicios → «Nuevo documento de Marcus con la selección»: el texto se
  abre en un documento nuevo, tal cual, sin convertir nada. En Finder,
  «Abrir en Marcus» abre los archivos de texto o Markdown seleccionados.
  Si no aparecen, Ajustes del Sistema → Teclado → Funciones rápidas de
  teclado → Servicios permite activarlos y darles un atajo. Los
  servicios siguen a la copia de Marcus que conoce el sistema: por eso,
  si abres Marcus desde Descargas o desde la imagen de disco, se ofrece a
  moverse a la carpeta Aplicaciones (puedes decir que no, y que no vuelva
  a preguntar).
- **Atajos (la app)**: Marcus ofrece seis acciones a la app Atajos,
  también visibles en Spotlight y en las Acciones rápidas de Finder:
  «Abrir en Marcus», «Crear documento Markdown» (el texto que le des, en
  un archivo nuevo de la carpeta que elijas, sin sobrescribir nada; con
  opción de abrirlo), «Obtener el texto del documento», «Añadir al
  documento» (al final, conservando codificación y fines de línea; si lo
  tienes abierto, el editor lo recarga), «Exportar documento» (HTML,
  PDF, RTF o Word, igual que el menú Archivo, junto al original o en la
  carpeta que indiques) y «Contar palabras». Trabajan con archivos, no
  con «lo que tengas abierto»: así un atajo puede exportar a PDF todos
  los `.md` de una carpeta desde Finder, o guardar lo que dictes a Siri
  como documento nuevo. Solo «Abrir en Marcus» (y «Crear» si se lo
  pides) muestran la app; el resto corre en segundo plano.
- **AppleScript**: Marcus tiene diccionario (ábrelo desde el Editor de
  Scripts): la suite estándar —documentos, ventanas, `open`, `close`,
  `save`, `print`, nombre, archivo, `modified`— y la propiedad `text`
  del documento, que se puede leer y cambiar
  (`tell application "Marcus" to get text of document 1`). Sirve para
  Hazel, Keyboard Maestro, Alfred, Raycast o cualquier script; también
  desde JavaScript (JXA). Cambiar el texto por script no se puede
  deshacer con ⌘Z, y la guía es de solo lectura.
- **Atajos personalizados**: Ajustes del Sistema → Teclado → Funciones
  rápidas de teclado → Atajos de app permite redefinir cualquier
  elemento de menú por su título exacto.
- **Accesibilidad**: Marcus funciona con VoiceOver — el esquema (cada
  encabezado dice su nivel), la barra de recuento, el editor, la vista
  previa y el indicador de ventana completa están etiquetados, y mostrar
  u ocultar la vista previa o el esquema se anuncia. También respeta el
  tamaño de texto del sistema (Ajustes del Sistema → Accesibilidad →
  Pantalla → Tamaño de texto): el editor, la interfaz y la vista previa
  crecen con él — relanza Marcus para aplicar un cambio. Para un ajuste
  rápido, por-app y al instante, usa el zoom del texto (⌘+ / ⌘- / ⌘0):
  amplía el editor y la vista previa sobre el tamaño del sistema, sin tocar
  las demás apps.

## Filosofía

La velocidad es una funcionalidad. Nativo siempre. Sin bases de datos,
sin workspaces, sin sincronización, sin web views en la ruta de edición.
Tus archivos te pertenecen.
