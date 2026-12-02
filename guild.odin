package fluxer

import "core:encoding/json"
import "core:fmt"
import "core:hash/xxhash"
import "core:time"

guilds_get_all :: proc(client: Client, allocator := context.allocator) -> ([dynamic]Guild, bool) {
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
	client: Client,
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
	client: Client,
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

// limit=50 only values of 1-100
messages_get :: proc(
	client: Client,
	channel_id: Snowflake,
	limit: int = 50,
	before: Snowflake = 0,
	after: Snowflake = 0,
	around: Snowflake = 0,
	allocator := context.allocator,
) -> (
	[dynamic]Message,
	bool,
) {
	context.allocator = allocator

	url := fmt.tprintf("/channels/{}/messages?limit={}", channel_id, limit)
	// url := fmt.tprintf(
	// 	"/channels/{}/?limit={}?before={}?after={}?around={}",
	// 	channel_id,
	// 	limit,
	// 	before,
	// 	after,
	// 	around,
	// )
	msgs_response, msgs_ok := route(client, url, allocator)
	if msgs_ok {
		msgs := make([dynamic]Message)
		json.unmarshal(str_to_bytes(msgs_response), &msgs)
		return msgs, true
	}

	return {}, false
}

message_send :: proc(client: Client, channel_id: Snowflake, content: string) {
	url := fmt.tprintf("/channels/{}/messages", channel_id)

	// TODO: nonce
	//  Fluxer remembers a nonce for 5 minutes, and sending it again in the same channel returns the first message.
	// Reuse the nonce when you retry a send.
	// Reusing it in a different channel within that time returns 404 UNKNOWN_MESSAGE.
	// For now, just xxhash.

	thing := fmt.tprintf("{}{}", content, time.now())
	d := xxhash.XXH32(transmute([]u8)thing)

	send_data := Send_Message_Data {
		nonce   = cast(int)d,
		content = content,
	}

	sent, sent_ok := post(client, url, send_data)
}

message_delete :: proc {
	message_delete_id,
	message_delete_message,
}

message_delete_id :: proc(client: Client, channel_id: Snowflake, message_id: Snowflake) {
	url := fmt.tprintf("/channels/{}/messages/{}", channel_id, message_id)
	post(client, url, body_data = "", method = .Delete)
}

message_delete_message :: proc(client: Client, message: Message) {
	message_delete_id(client, message.channel_id, message.id)
}

messages_delete_bulk :: proc {
	messages_delete_bulk_messages,
	messages_delete_bulk_message_ids,
}

messages_delete_bulk_messages :: proc(
	client: Client,
	channel_id: Snowflake,
	messages: []Message,
) -> bool {
	url := fmt.tprintf("/channels/{}/messages/bulk-delete", channel_id)

	msg_ids := make([]Snowflake, len = len(messages), allocator = context.temp_allocator)
	for m, idx in messages {
		msg_ids[idx] = m.id
	}

	bulk_delete_data := Bulk_Delete_Messages_Data {
		message_ids = msg_ids,
	}

	sent, sent_ok := post(client, url, bulk_delete_data)

	return sent_ok
}

messages_delete_bulk_message_ids :: proc(
	client: Client,
	channel_id: Snowflake,
	message_ids: []Snowflake,
) -> bool {
	url := fmt.tprintf("/channels/{}/messages/bulk-delete", channel_id)

	bulk_delete_data := Bulk_Delete_Messages_Data {
		message_ids = message_ids,
	}
	sent, sent_ok := post(client, url, bulk_delete_data)

	return sent_ok
}
