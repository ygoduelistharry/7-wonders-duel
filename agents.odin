package swd_ui

import "core:log"
import swd "swd_engine"

Agent :: enum {
	Randy_Savage,
	Claire_Voyant,
}

load_ai_thread_data :: proc(game: ^swd.Game, agent: Agent) -> AI_Thread_Data {
	switch agent {
	case .Randy_Savage:
		{
			return {game = game, move_selector = swd.get_move_random, think_time_ms = 1500}
		}
	case .Claire_Voyant:
		{
			return {
				game = game,
				move_selector = swd.get_move_cheating_mcts_uct,
				think_time_ms = 3000,
			}
		}
	}
	log.warnf("Agent %v did not load correctly!", agent)
	return {}
}

