"""Proyección (censura) del estado global del juego por jugador.

Ubicación: server/rommy/app/view_factory.py
Basado en la entrega de ID-0022 (Ragnier Figueroa), corregido e integrado con:
- ViewFactory.project(state, player_id) devuelve el diccionario de vista
  censurada sin mutar el estado original (deepcopy).
- Soporta players como dict (claves int o str) o como list de dicts/PlayerState.
- Conserva mano propia (CardInstance con def_id: C_A, D_10, P_J, T_7, JOKER).
- Reemplaza manos rivales y draw_pile por {"count": N}.
- Deja en discard_pile solo {"top": carta_superior, "count": ocultas}.
- Empaqueta en Envelopes oficiales STATE_PATCH y STATE_SNAPSHOT.
"""

from __future__ import annotations

import copy
from typing import Any

from rommy.net.errors import build_envelope


def _same_player(candidate_id: Any, target_id: Any) -> bool:
    """Compara IDs de jugador tolerando int vs str (por serialización JSON)."""
    if candidate_id == target_id:
        return True
    return str(candidate_id) == str(target_id)


class ViewFactory:
    """Genera vistas filtradas (anti-cheat) del estado autoritativo de partida."""

    @staticmethod
    def project(state: dict[str, Any], player_id: int | str) -> dict[str, Any]:
        """Clona profundamente el estado y censura toda información oculta para player_id."""
        view: dict[str, Any] = copy.deepcopy(state)

        # 1. Mazo de robo (draw_pile): solo conteo
        draw_pile = view.get("draw_pile", [])
        if isinstance(draw_pile, list):
            view["draw_pile"] = {"count": len(draw_pile)}
        elif isinstance(draw_pile, dict) and "count" in draw_pile:
            view["draw_pile"] = {"count": int(draw_pile["count"])}
        else:
            view["draw_pile"] = {"count": 0}

        # 2. Pila de descarte (discard_pile): solo carta superior visible + conteo ocultas
        discard_pile = view.get("discard_pile", [])
        if isinstance(discard_pile, list):
            if discard_pile:
                view["discard_pile"] = {
                    "top": discard_pile[-1],
                    "count": len(discard_pile) - 1,
                }
            else:
                view["discard_pile"] = {
                    "top": None,
                    "count": 0,
                }
        elif isinstance(discard_pile, dict) and "top" in discard_pile and "count" in discard_pile:
            view["discard_pile"] = {
                "top": discard_pile["top"],
                "count": int(discard_pile["count"]),
            }
        else:
            view["discard_pile"] = {"top": None, "count": 0}

        # 3. Jugadores: mano propia completa (CardInstance + def_id), rivales solo {"count": N}
        players = view.get("players")
        if isinstance(players, dict):
            for pid, player_data in players.items():
                if not isinstance(player_data, dict):
                    continue
                if _same_player(pid, player_id):
                    continue
                hand = player_data.get("hand", [])
                count = len(hand) if isinstance(hand, list) else int(hand.get("count", 0)) if isinstance(hand, dict) else 0
                player_data["hand"] = {"count": count}
        elif isinstance(players, list):
            for player_data in players:
                if not isinstance(player_data, dict):
                    continue
                pid = player_data.get("id", player_data.get("player_id"))
                if _same_player(pid, player_id):
                    continue
                hand = player_data.get("hand", [])
                count = len(hand) if isinstance(hand, list) else int(hand.get("count", 0)) if isinstance(hand, dict) else 0
                player_data["hand"] = {"count": count}

        return view

    @staticmethod
    def build_state_patch(
        state: dict[str, Any],
        player_id: int | str,
        *,
        events: list[dict[str, Any]] | None = None,
        ack: int = 0,
        room: str = "",
        msg_id: str | None = None,
    ) -> dict[str, Any]:
        """Proyecta la vista y la empaqueta en el Envelope oficial STATE_PATCH."""
        projected_view = ViewFactory.project(state, player_id)
        return build_envelope(
            "STATE_PATCH",
            {
                "events": events if events is not None else [],
                "view": projected_view,
                "ack": ack,
            },
            room=room,
            seq=ack,
            msg_id=msg_id,
        )

    @staticmethod
    def build_state_snapshot(
        state: dict[str, Any],
        player_id: int | str,
        *,
        seq: int = 0,
        room: str = "",
        msg_id: str | None = None,
    ) -> dict[str, Any]:
        """Proyecta la vista y la empaqueta en el Envelope oficial STATE_SNAPSHOT."""
        projected_view = ViewFactory.project(state, player_id)
        return build_envelope(
            "STATE_SNAPSHOT",
            {
                "view": projected_view,
                "seq": seq,
            },
            room=room,
            seq=seq,
            msg_id=msg_id,
        )
