--!strict
--[[
	AchievementsAndGroups.luau
	Milestone 5 extensible data-driven foundation hooks for:
	  1. Classic Habbo Hotel Achievements & Badge Milestones
	  2. Vintage 2005-2006 Collectibles / Super-Rare Series Metadata
	  3. Communities / Habbo Groups Hooks (group badge, home room, member roster schema)
	Zero post-2006 UI bloat — pure typed shared contracts & evaluators ready for live expansion.
]]

export type AchievementDef = {
	read id: string,
	read title: string,
	read description: string,
	read metricKey: string,
	read targetCount: number,
	read rewardBadgeCode: string,
	read rewardCredits: number,
}

export type CollectibleDef = {
	read defId: string,
	read series: string,
	read releaseEra: string,
	read rarityTier: "Classic" | "HC" | "Rare" | "SuperRare",
}

export type GroupRecord = {
	groupId: string,
	name: string,
	description: string,
	badgeCode: string,
	homeRoomId: string?,
	ownerUserId: number,
	memberUserIds: { number },
}

local Achievements: { AchievementDef } = table.freeze({
	table.freeze({
		id = "ach_first_room",
		title = "Room Architect",
		description = "Create your very first classic Habbo Guest Room.",
		metricKey = "roomsCreated",
		targetCount = 1,
		rewardBadgeCode = "GLD",
		rewardCredits = 25,
	}),
	table.freeze({
		id = "ach_first_trade",
		title = "Fair Trader",
		description = "Complete a safe two-phase furni trade with another Habbo.",
		metricKey = "tradesCompleted",
		targetCount = 1,
		rewardBadgeCode = "HC1",
		rewardCredits = 25,
	}),
	table.freeze({
		id = "ach_rare_collector",
		title = "2005 Rare Collector",
		description = "Own at least 3 classic 2005-2006 Rare or Habbo Club items.",
		metricKey = "raresOwned",
		targetCount = 3,
		rewardBadgeCode = "HC2",
		rewardCredits = 50,
	}),
	table.freeze({
		id = "ach_hotel_explorer",
		title = "Public Space Regular",
		description = "Visit all 5 iconic 2005 Public Spaces.",
		metricKey = "publicSpacesVisited",
		targetCount = 5,
		rewardBadgeCode = "SHA",
		rewardCredits = 30,
	}),
})

local function makeCollectible(d: CollectibleDef): CollectibleDef
	return table.freeze(d)
end

local Collectibles: { [string]: CollectibleDef } = {
	throne = makeCollectible({ defId = "throne", series = "2005 Super Rares", releaseEra = "2003-2005", rarityTier = "SuperRare" }),
	club_sofa = makeCollectible({ defId = "club_sofa", series = "Habbo Club Month 1", releaseEra = "2003-2006", rarityTier = "HC" }),
	majestic_chair = makeCollectible({ defId = "majestic_chair", series = "Habbo Club Classics", releaseEra = "2004-2006", rarityTier = "HC" }),
	dragon_lamp = makeCollectible({ defId = "dragon_lamp", series = "2005 Monthly Rares", releaseEra = "2005", rarityTier = "Rare" }),
	holo_boy = makeCollectible({ defId = "holo_boy", series = "2005 Sci-Fi Rares", releaseEra = "2005", rarityTier = "Rare" }),
	cola_machine = makeCollectible({ defId = "cola_machine", series = "2005 Drink Dispensers", releaseEra = "2005", rarityTier = "Rare" }),
	samovar = makeCollectible({ defId = "samovar", series = "2005 Rare Dispensers", releaseEra = "2005", rarityTier = "Rare" }),
	ice_cream_maker = makeCollectible({ defId = "ice_cream_maker", series = "2005 Summer Rares", releaseEra = "2005", rarityTier = "Rare" }),
	gold_trophy = makeCollectible({ defId = "gold_trophy", series = "Classic Trophies", releaseEra = "2004-2006", rarityTier = "Classic" }),
}

local AchievementsAndGroups = {}
AchievementsAndGroups.Achievements = Achievements
AchievementsAndGroups.Collectibles = table.freeze(Collectibles)

function AchievementsAndGroups.evaluateUnlocked(metrics: { [string]: number }): { AchievementDef }
	local unlocked: { AchievementDef } = {}
	for _, ach in Achievements do
		local value = metrics[ach.metricKey] or 0
		if value >= ach.targetCount then
			table.insert(unlocked, ach)
		end
	end
	return unlocked
end

function AchievementsAndGroups.getCollectible(defId: string): CollectibleDef?
	return Collectibles[defId]
end

function AchievementsAndGroups.createGroupRecord(
	groupId: string,
	name: string,
	description: string,
	badgeCode: string,
	ownerUserId: number,
	homeRoomId: string?
): GroupRecord
	return {
		groupId = groupId,
		name = name,
		description = description,
		badgeCode = badgeCode,
		homeRoomId = homeRoomId,
		ownerUserId = ownerUserId,
		memberUserIds = { ownerUserId },
	}
end

return table.freeze(AchievementsAndGroups)
