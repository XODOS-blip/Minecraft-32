# PROYECTO NEXUS — AETHERION

> **Paquete limpio para GitHub:** este repositorio contiene únicamente el proyecto y sus recursos. Godot, las plantillas Android, SDKs, keystores y APKs se descargan/generan durante GitHub Actions y no deben subirse al repositorio.

Prototipo de sandbox voxel para Android en Godot 4.3. Nexus amplía el mundo de VoxelCraft con sistemas simulados de memoria, facciones, evolución de base, eventos y una dimensión experimental.

## Sistemas incluidos en esta versión

- **Bus de eventos local:** los sistemas publican sucesos (`player_build`, `player_destroy`, `base_evolved`, `void_cycle`, `ai_director_event`) y mantienen un registro acotado para depuración.
- **Memoria de NPC:** Astra y Morrow guardan hasta 12 acciones recientes del jugador. Astra puede responder teniendo en cuenta la última acción registrada.
- **Facciones Orden y Caos:** construir aumenta la influencia de Orden; destruir aumenta la influencia de Caos. El informe Nexus muestra cuál lleva ventaja.
- **Base central evolutiva:** después de cada cuatro acciones de construcción/destrucción se amplía una estructura defensiva, hasta tres etapas.
- **El Vacío Cuántico:** se entra y sale con el botón de dimensión. Tiene una plataforma segura, ruinas flotantes, gravedad alternante y bloques experimentales que cambian cada ocho segundos. Su ambientación distingue un ciclo de día/noche usando la hora local del dispositivo.
- **Director de eventos:** turnos rotativos de estilos Grok, ChatGPT y DeepSeek con presupuesto de eventos y enfriamiento para evitar spam.
- **Persistencia:** el guardado incluye etapa de base, influencia de facciones y reputación junto con el mundo.

## Qué significa “IA” en este prototipo

Los tres directores y los NPC son **simulaciones locales basadas en reglas**, no conexiones reales a Grok, ChatGPT o DeepSeek. No se envían datos a servicios externos. Una integración real necesitaría APIs, claves protegidas en un servidor, moderación, límites de coste y autoridad del servidor; nunca se deben incluir claves privadas dentro del APK.

La memoria actual es una lista corta de acciones, no embeddings ni memoria semántica. La traición, alianzas complejas, diálogos generativos y decisiones autónomas avanzadas quedan para fases posteriores.

## Controles

- Movimiento: botones inferiores izquierdos.
- Mirar: arrastrar el lado derecho.
- Saltar, Romper y Poner: botones de acción.
- Barra de bloques: seleccionar material.
- Modo: Supervivencia / Creativo.
- Guardar / Cargar: persistencia local.
- Crear LAN / Unirse: conexión experimental por Wi-Fi, UDP 2456.
- Entrar / salir del Vacío: cambiar de dimensión.
- Informe Nexus: ver estado de facciones, memoria y base.
- Hablar con Astra: respuesta contextual sencilla.

## Compilación Android

El workflow está en `.github/workflows/android.yml`. Usa `android-actions/setup-android@v4` y evita el paquete obsoleto `tools` que provocaba el fallo del SDK. Sube el contenido del ZIP a la raíz del repositorio y ejecuta GitHub Actions. La compilación debe considerarse pendiente hasta que el workflow termine correctamente y publique el APK.

## Limitaciones y siguientes fases

- El mundo sigue siendo un prototipo de tamaño limitado y usa un cuerpo físico por bloque; no es todavía un mundo infinito por chunks.
- La gravedad variable se aplica al jugador; no hay simulación física completa de cada entidad.
- Los bloques del Vacío alternan de forma controlada; no existe todavía un autómata celular completo ni biomas con transiciones avanzadas.
- Los NPC tienen memoria limitada y no forman alianzas o traiciones autónomas todavía.
- La base evoluciona por hitos simples, no por un grafo complejo de decisiones.
- Los eventos tienen estilos rotativos simulados, no son generados por tres servicios de IA conectados.
- El multijugador LAN heredado es experimental y todavía no sincroniza todos los estados Nexus, inventario, salud o memoria.
- El código y los shaders no se han ejecutado en Godot dentro de este entorno; se requiere validar el proyecto y la compilación en GitHub Actions.

## Estructura

- `scripts/game.gd`: mundo, jugador, interfaz, guardado y LAN.
- `scripts/nexus_core.gd`: bus de eventos, memoria, facciones, base, eventos y Vacío.
- `assets/`: texturas y shaders.
- `.github/workflows/android.yml`: compilación Android.


### Actualización del workflow Android

Esta versión configura explícitamente `ANDROID_HOME`/`ANDROID_SDK_ROOT`, instala los componentes Android con `sdkmanager --sdk_root`, comprueba Java, ADB, las plantillas de exportación y el keystore, y guarda registros detallados de importación y exportación de Godot para identificar cualquier error restante.


### Corrección adicional de licencias Android

Se reemplazó `yes | sdkmanager --licenses` por una entrada de respuestas `y` finita. Así se evita que `yes` termine con `Broken pipe` bajo `pipefail` después de que sdkmanager acepta las licencias.
