extends RefCounted
## Serialização do progresso real do personagem (não apenas visual).
## Usado pelo salvamento local, pela nuvem e pela restauração de conta.
##
## A conversão completa vive em PlayerSave (world/player/player_save.gd):
## equipamentos com instâncias, mochila, Livros de Adição aplicados e bônus
## permanentes. Este módulo é apenas a porta de entrada usada por Account.

static func to_dict(profile: PlayerProfile) -> Dictionary:
	return PlayerSave.to_dict(profile)

static func apply(profile: PlayerProfile, data: Dictionary) -> void:
	PlayerSave.from_dict(profile, data)
