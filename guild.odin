package fluxer

import "core:encoding/json"
import "core:fmt"

guilds_get_all :: proc(
	client: Fluxer_Client,
	allocator := context.allocator,
) -> (
	[dynamic]Guild,
	bool,
) {
	context.allocator = allocator

	res, guilds_ok := route(client, "/users/@me/guilds", allocator)
	if guilds_ok {
		list := make([dynamic]Guild, allocator = allocator)
		json.unmarshal(str_to_bytes(res), &list)
		return list, true
	}

	return {}, false
}

guild_get :: proc(
	client: Fluxer_Client,
	guild_id: Snowflake,
	allocator := context.allocator,
) -> (
	Guild,
	bool,
) {
	context.allocator = allocator

	res, guild_ok := route(client, fmt.tprintf("/guilds/{}", guild_id), allocator)
	if guild_ok {
		guild: Guild
		json.unmarshal(str_to_bytes(res), &guild)
		return guild, true
	}

	return {}, false
}

channel_get :: proc(
	client: Fluxer_Client,
	channel_id: Snowflake,
	allocator := context.allocator,
) -> (
	Channel,
	bool,
) {
	context.allocator = allocator

	url := fmt.tprintf("/channels/{}", channel_id)
	ch, ch_ok := route(client, url, allocator)
	if ch_ok {
		channel: Channel
		json.unmarshal(str_to_bytes(ch), &channel)
		return channel, true
	}

	return {}, false
}
