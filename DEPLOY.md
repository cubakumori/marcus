# DEPLOY — Build de release y distribución

Marcus es una app de escritorio para macOS: aquí "desplegar" significa
producir un `Marcus.app` distribuible. La estrategia de distribución está
decidida en el [ROADMAP](ROADMAP.md) (D8 y D9): **releases de GitHub** con
`.dmg` firmado ad-hoc. Developer ID, notarización y Sparkle quedan
documentados al final por si algún día se crea la cuenta de Apple Developer;
el App Store se evaluará después.

## Estado actual

Hay versiones etiquetadas (última publicada: v0.16.0, solo tag; hasta la
v0.11.0, releases con `.app` y `.dmg` firmados ad-hoc). El binario se construye con SwiftPM y el Info.plist va
embebido en el ejecutable, así que para desarrollo basta con:

```sh
swift build -c release
.build/release/Marcus
```

## Modelo de distribución decidido (2026-10-04)

Cuando exista la cuenta de Apple Developer y la versión con sandbox
(ROADMAP, «Presentación»): **un precio, un canal**. Los binarios se venden
solo en la Mac App Store; GitHub conserva el código (AGPL), los tags y
las instrucciones para compilarlo, sin releases ni `.dmg`. El README
enlaza a la compra. En ese momento, el checklist de abajo cambia «adjuntar
el .dmg al release» por «subir a App Store Connect», los releases antiguos
con `.dmg` se retiran, y `build-dmg.sh` queda para las rondas manuales.
Hasta entonces, el proceso vigente es el que describe este documento.

## Generar Marcus.app y el .dmg

```sh
scripts/build-dmg.sh
```

Deja en `dist/` un `Marcus.app` (binario universal arm64 + x86_64, firmado
ad-hoc) listo para arrastrar a `/Applications`, y un `Marcus-X.Y.Z.dmg` con
el enlace a Applications dentro. La versión se lee del Info.plist.

`MARCUS_SKIP_DMG=1 scripts/build-dmg.sh` deja solo el `Marcus.app`, sin
`.dmg` (lo justo para una ronda manual).

### Bundle de prueba con sandbox

```sh
scripts/build-sandboxed.sh
```

Deja en `dist/` un `Marcus-sandbox.app`: el mismo bundle, firmado ad-hoc
con `Resources/Marcus.entitlements` (App Sandbox, archivos elegidos por
el usuario, marcadores, impresión y cliente de red —este último solo
para que WebKit arranque al imprimir y exportar a PDF—) y con el
identificador `com.cubakumori.marcus.test`, de modo que su contenedor
(`~/Library/Containers/com.cubakumori.marcus.test`), sus preferencias y
su estado no tocan los del Marcus real. No es distribuible: sirve para
medir qué funciona dentro del sandbox antes de la App Store. Qué se
midió y cómo, en el ROADMAP, «Candidatas». Solo en este bundle actúan
los permisos de carpeta (franja «Permitir…» de la vista previa, hoja
previa al exportar, ⌘-clic relativo): fuera de sandbox son no-op.

Además del binario, el script mete en el `.app` lo que solo existe como
bundle: los `.lproj` de `Resources/` (títulos de Servicios y cadenas de
las acciones de Atajos), el diccionario AppleScript `Marcus.sdef` y
`Metadata.appintents`, los metadatos de las acciones de Atajos. Estos
últimos los genera Xcode en sus proyectos y SwiftPM no: el script compila
con `-emit-const-values` y pasa los `.swiftconstvalues` del módulo Marcus
por `appintentsmetadataprocessor`; `scripts/verify-intents.sh` comprueba
después, sin lanzar nada, que están las seis acciones con sus cadenas en
español e inglés y el sdef. Si una acción nueva no aparece en Atajos, lo
primero es mirar esa salida. El ejecutable suelto (`swift build`) no tiene
ni acciones ni diccionario; para probarlos hace falta el bundle.

`dist/` está en `.gitignore`; los bundles no se versionan.

### Qué implica la firma ad-hoc para quien descarga

En la máquina donde se compiló, la app abre sin avisos. Descargada de
internet (p. ej. desde un release de GitHub), Gatekeeper la bloqueará la
primera vez por no estar notarizada:

- **macOS 14 o anterior**: clic derecho sobre la app → Abrir → Abrir.
- **macOS 15 (Sequoia) o posterior**: intentar abrirla una vez, luego
  Ajustes del Sistema → Privacidad y seguridad → botón «Abrir de todos
  modos», y autenticarse.

Conviene incluir estas dos líneas en las notas de cada release de GitHub.

Si el usuario abre Marcus desde Descargas, el Escritorio o dentro del
`.dmg`, la app se ofrece a moverse a Aplicaciones y se relanza desde allí
(`MoveToApplications`); con «No volver a preguntar» no insiste. En
sandbox (el bundle de prueba y la futura versión de la App Store) la
oferta no existe. Para las
pruebas con `dist/Marcus.app` basta responder «No mover», o lanzar con
`-MarcusSkipMoveToApplications YES`.

## Checklist de release

1. `swift test` en verde, y CI en verde en el último push.
2. Presupuestos de rendimiento del ROADMAP verificados en release
   (`swift test -c release`; son bloqueantes) y arranque re-auditado con
   `-MarcusDebugDumpLaunchTime` sobre el bundle (< 500 ms templado).
3. Actualizar `CFBundleShortVersionString` e incrementar `CFBundleVersion`
   en [Sources/Marcus/Info.plist](Sources/Marcus/Info.plist).
4. Mover lo hecho de `[Sin publicar]` a la nueva versión en
   [CHANGELOG.md](CHANGELOG.md) con la fecha del día.
5. Commit de release y tag anotado: `git tag -a vX.Y.Z -m "Marcus X.Y.Z"`.
6. Generar el bundle (apartado anterior) y prueba de humo manual: abrir,
   editar, guardar, buscar, cerrar y reabrir (sesión restaurada).
7. Push del commit y **solo del tag nuevo** (`git push && git push origin
   vX.Y.Z`; no `--tags`: el `v0.5.0` local difiere del remoto). Desde
   2026-10-04 (ROADMAP, «Presentación») **no se crea release en GitHub ni
   se adjunta el `.dmg`**: las notas de la versión son la entrada del
   CHANGELOG, y los binarios se venderán en la Mac App Store cuando exista
   la 1.0. Los releases anteriores (0.8.0–0.11.0) se quedan hasta
   entonces. El `.dmg` generado sirve para la ronda manual y para
   instalarlo en este Mac.

## CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) ejecuta en cada
push a `main` y en cada pull request, sobre un runner macOS:
`swift build`, `swift test` y una comprobación de que los `.lproj`
commiteados están al día con los `.xcstrings` (`compile-strings.sh` sin
diff). Solo en debug, a propósito: los presupuestos de rendimiento
(`swift test -c release`) se miden en la máquina de referencia y en un
runner compartido darían falsos rojos; siguen siendo un paso local y
bloqueante del checklist de release.

## Pendiente

- **Release automatizada**: que un tag `vX.Y.Z` genere el `.dmg` en CI y
  lo adjunte al release de GitHub. Hoy el `.dmg` se construye en local.

## Si algún día hay cuenta de Apple Developer (proceso documentado, no activo)

Requisito: cuenta de pago de Apple Developer (99 €/año). Con ella, la app
se distribuye sin fricción de Gatekeeper, y además **las acciones de
Atajos empiezan a ejecutarse**: el intermediario de App Intents del
sistema (`linkd`) rechaza los procesos sin identificador de equipo
(«requiresValidatedBundle»), así que con la firma ad hoc las acciones se
ven pero no corren. Pasos, en orden:

1. **Certificado**: en developer.apple.com → Certificates, crear uno de tipo
   «Developer ID Application» e instalarlo en el llavero. Identificar el
   `TEAMID` (Membership).

2. **Firma con hardened runtime** (requisito de la notarización). En
   `build-dmg.sh`, sustituir la firma ad-hoc por:

   ```sh
   codesign --force --options runtime --timestamp \
     --sign "Developer ID Application: NOMBRE (TEAMID)" "$APP"
   ```

   Nota (D8): los entitlements del sandbox ya se firman desde un script
   (`build-sandboxed.sh`, prueba del 2026-11-21) sin proyecto Xcode; la
   migración a Xcode/xcodegen solo haría falta por recursos más
   complejos (una extensión, App Store Connect).

3. **Notarización** (una vez por release, sobre el `.dmg` ya firmado):

   ```sh
   # Una sola vez: guardar credenciales en el llavero
   # (la contraseña es una "app-specific password" de appleid.apple.com)
   xcrun notarytool store-credentials marcus-notary \
     --apple-id CORREO --team-id TEAMID --password APP_SPECIFIC_PASSWORD

   # En cada release
   xcrun notarytool submit "dist/Marcus-X.Y.Z.dmg" \
     --keychain-profile marcus-notary --wait
   xcrun stapler staple "dist/Marcus-X.Y.Z.dmg"
   ```

   `--wait` espera el veredicto (minutos). Si falla, `xcrun notarytool log
   <submission-id> --keychain-profile marcus-notary` explica el motivo.

4. **Actualizaciones con Sparkle 2** (opcional, tras lo anterior):
   dependencia SwiftPM `sparkle-project/Sparkle`, generar el par de claves
   EdDSA con su herramienta `generate_keys`, añadir `SUFeedURL` (URL del
   `appcast.xml`, p. ej. en GitHub Pages o en los assets del release) y
   `SUPublicEDKey` al Info.plist, y publicar cada release en el appcast
   firmado con `generate_appcast`. Hasta entonces, actualizar es descargar
   el `.dmg` nuevo del release.
