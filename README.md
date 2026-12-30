# droidOSS para iOS

Mando Xbox 360 por Wi-Fi para el servidor Windows de
https://github.com/kakashi812/droidOSS . El servidor permanece sin cambios.

## Compilar desde Windows

1. Sube todos los archivos a un repositorio de GitHub, incluida la carpeta .github.
2. Abre Actions > Crear IPA. Un push inicia la compilación. También puedes usar Run workflow.
3. Cuando termine correctamente, descarga el artefacto DroidOSS-ipa y extrae DroidOSS.ipa.
4. Instala la IPA con SideStore o Sideloadly y tu Apple ID. La IPA está sin firmar y la herramienta de instalación debe firmarla.

## Conectar

Inicia el servidor original en Windows. Conecta el iPhone y la PC a la misma red local. Abre la app, permite el acceso a la red local e introduce la IP local de la PC. Pulsa Conectar. Comprueba los botones y los sticks en el servidor.

## Estado

El formato UDP se ha comparado con el código Android y C# original. El proyecto requiere una compilación en macOS mediante GitHub Actions y una prueba real con el servidor para confirmar su funcionamiento.

## Licencia

GPL-3.0. Consulta LICENSE.

Créditos al proyecto original [droidOSS](https://github.com/kakashi812/droidOSS), de kakashi812 y sus colaboradores. El código original también acredita a Ishan. Este repositorio contiene un port independiente para iOS en SwiftUI.
