# Rommy 500

Proyecto de migración de **The Wheel** y **Domain of Fire** a Godot 4, con una sola base lógica y dos skins visuales. El juego apunta a un multijugador online con servidor Python autoritativo; en este estado inicial está implementada la base del menú y la pantalla de lobby con botones.

## Estado inicial

Este repositorio representa el **punto de partida** del proyecto.

### Implementado

- [x] Proyecto Godot 4.7 configurado con renderer **Compatibility (GL)**.
- [x] Resolución base `1280x720`, modo `canvas_items`, aspecto `expand`.
- [x] Sistema de skins con `SkinData` y `SkinManager`.
- [x] Dos skins cargables: `wheel` y `domain`.
- [x] Menú principal con fondo, logo y música según la skin activa.
- [x] Botones del menú por skin mediante `GameButton` (`TextureButton` + `Label` opcional).
- [x] Hover visual y sonido de clic en botones.
- [x] Modal de reglas con estilo básico, texto de reglas y botón de cerrar.
- [x] Pantalla de lobby para ambas skins, por ahora con botones: Crear sala, Unirse a sala y Volver.
- [x] Navegación inicial: `JUGAR` abre el lobby y `Volver` regresa al menú.
- [x] Autoloads iniciales: `GameConfig`, `SkinManager`, `AudioManager`.

## Skins

La skin activa se define en `autoload/game_config.gd`:

```gdscript
const SKIN := "domain"   # "domain" o "wheel"
```

- **domain**: usa las imágenes propias de Domain of Fire.
- **wheel**: usa `boton_base.png` con texto dorado encima para los botones del menú.

## Cómo ejecutar

1. Abrir el proyecto con **Godot 4.7.x**.
2. Verificar que el renderer sea **Compatibility**.
3. Ejecutar la escena principal con **F5**.
4. Para cambiar de skin, editar `autoload/game_config.gd` y poner `"domain"` o `"wheel"`.

## Equipo y organización

El trabajo se organiza en 4 departamentos:

- **Red**: protocolo, conexión, sincronización, reconexión, servidor/cliente.
- **Diseño**: UI, skins, assets, animaciones, experiencia visual.
- **Backend**: lógica de juego, reglas, validaciones, estado autoritativo, servidor Python.
- **Testing**: pruebas manuales, pruebas automatizadas, casos borde, reportes de bugs.

## Reglas de ramas

### Ramas principales

- `main`: versión estable. No se trabaja directo acá.
- `develop`: rama de integración. Todo lo terminado entra primero acá.

### Ramas de trabajo

Cada cambio se hace en una rama desde `develop`, con este formato:

```text
<departamento>/<tipo>/<descripcion-corta>
```

Departamentos permitidos:

- `red`
- `diseno`
- `backend`
- `testing`

Tipos sugeridos:

- `feat`: funcionalidad nueva
- `fix`: corrección
- `test`: pruebas
- `docs`: documentación
- `refactor`: cambio interno sin cambiar comportamiento

Ejemplos:

- `red/feat/protocolo-lobby`
- `diseno/feat/modal-por-skin`
- `backend/feat/validar-seguidilla`
- `testing/test/casos-puntaje`

### Reglas básicas

1. **No hacer commit directo a `main` ni `develop`**.
2. Antes de empezar, actualizar la rama local: `git pull origin develop`.
3. Una rama debe tener **un objetivo claro**; evitar mezclar red, diseño, backend y testing en el mismo cambio si no es necesario.
4. Los commits deben ser cortos y descriptivos, por ejemplo: `diseno: agregar hover a botones del menu`.
5. Antes de abrir PR, probar el cambio localmente y indicar qué se probó.
6. Todo PR va hacia `develop`, salvo hotfix acordado por el equipo.
7. Un cambio no se fusiona si rompe la ejecución del proyecto o deja errores evidentes en consola.
8. Si un cambio toca una parte compartida (`core/`, autoloads, protocolo, estructura), avisar al departamento afectado antes de fusionar.

## Notas del estado inicial

- El botón **JUGAR** abre el lobby; los botones de lobby todavía no tienen lógica de salas.
- El modal de reglas existe, pero aún debe adaptarse visualmente por skin.
- No hay servidor ni lógica de partida implementada en este commit inicial.
