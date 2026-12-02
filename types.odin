package fluxer

// Bit layout of snowflake. Similar to Discord but NOT exactly matching.
// Timestamp	62 to 22	Milliseconds since the Fluxer epoch, 2015-01-01T00:00:00.000Z
// Worker ID	21 to 12	The worker that issued the ID, from 0 through 1023
// Sequence	11 to 0	A per-worker counter, from 0 through 4095
Snowflake :: distinct u64

ISO8601 :: string

Instance_Discovery :: struct {
	codename:         string, // Optional
	api_code_version: int,
	// Just leaving this as a reminder
	// for myself in the future
	// that the JSON core lib is clever because you can
	// EITHER use a map OR have them as struct members explicitly, both work.
	// endpoints:        map[string]string,
	endpoints:        struct {
		api_public: string,
		gateway:    string,
	},
	limits:           Limit_Configuration,
}

Limit_Rule :: struct {
	id:        string, // The rule ID
	filters:   Limit_Filter, // What selects the rule, omitted when it always matches
	overrides: map[string]int, // 	Values keyed by limit key. Negative values are ignored
}

Limit_Filter :: struct {
	traits:        [dynamic]string,
	guildFeatures: [dynamic]string,
}

// Due to the nature of Fluxer being able to be forked instances, these can change per instance!
Limit_Configuration :: struct {
	version:          int,
	traitDefinitions: [dynamic]string,
	rules:            [dynamic]Limit_Rule,
	defaultsHash:     string,
}

Guild :: struct {
	id:            Snowflake,
	name:          string, // 1-100 characters
	icon:          Maybe(string),
	banner:        Maybe(string),
	banner_width:  Maybe(int),
	banner_height: Maybe(int),
	splash:        Maybe(string),
	channels:      [dynamic]Channel,
}

Guild_Role :: struct {
	id:            Snowflake,
	name:          string,
	color:         int,
	position:      int,
	permissions:   string,
	hoist:         bool,
	mentionable:   bool,
	icon:          Maybe(string),
	unicode_emoji: Maybe(string),
}

Guild_Member :: struct {
	user:                         Partial_User,
	nick:                         Maybe(string),
	avatar:                       Maybe(string),
	banner:                       Maybe(string),
	accent_color:                 Maybe(int),
	roles:                        [dynamic]Snowflake,
	joined_at:                    ISO8601,
	mute:                         bool,
	deaf:                         bool,
	communication_disabled_until: ISO8601,
	profile_flags:                bit_set[Profile_Flag],
	mention_flags:                Reply_Mention_Preference,
}

Profile_Flag :: enum u8 {
	Avatar_Unset,
	Banner_Unset,
}

Reply_Mention_Preference :: enum u8 {
	No_Preference     = 0,
	Prefer_Mention    = 1,
	Prefer_No_Mention = 2,
}

Channel_Type :: enum u16 {
	Guild_Text = 0,
	DM,
	Guild_Voice,
	Group_DM,
	Guild_Category,
	Guild_Announcement,
	Announcement_Thread = 10,
	Public_Thread,
	Private_Thread,
	Guild_Forum = 15,
	Guild_Media = 16,
	Guild_Link = 998,
	DM_Personal_Notes = 999,
}

Channel :: struct {
	id:       Snowflake,
	type:     Channel_Type,
	guild_id: Snowflake, // Optional,
	name:     string, // Optional,
}

User :: struct {
	id:            Snowflake,
	username:      string, // The username (1-32 ASCII letters, digits or underscores)
	discriminator: string,
	global_name:   Maybe(string),
	avatar:        Maybe(string),
	avatar_color:  Maybe(int), // The 24-bit RGB color taken from the avatar, or null
	is_bot:        bool,
}

Partial_User :: struct {
	id:            Snowflake,
	username:      string, // The username (1-32 ASCII letters, digits or underscores)
	discriminator: string,
	global_name:   Maybe(string),
	avatar:        Maybe(string),
	avatar_color:  Maybe(int), // The 24-bit RGB color taken from the avatar, or null
	bot:           bool, // Optional,
	system:        bool, // Optional,
	flags:         int,
	mention_flags: int, // Optional,
}

Message_Type :: enum u8 {
	Default = 0,
	Recipient_Add,
	Recipient_Remove,
	Call,
	Channel_Name_Change,
	Channel_Icon_Change,
	Channel_Pinned_Message,
	User_Join = 7,
	Channel_Follow_Add = 12,
	Thread_Created = 18,
	Reply = 19,
	Thread_Starter_Message = 21,
}

Message_Flag :: enum u8 {
	Crossposted,
	Is_Crosspost,
	Suppress_Embeds,
	Source_Message_Deleted,
	Has_Thread,
	Failed_To_Mention_Some_Roles_In_Thread,
	Suppress_Notifications,
	Voice_Message,
}

Message :: struct {
	id:         Snowflake,
	channel_id: Snowflake,
	author:     Partial_User,
	webhook_id: Snowflake, // Optional,
	type:       Message_Type,
	flags:      bit_set[Message_Flag],
	content:    string,
}

Send_Message_Data :: struct {
	nonce:   int, // Optional
	content: string, // Optional
	tts:     bool, // Optional
}

Bulk_Delete_Messages_Data :: struct {
	message_ids: []Snowflake,
}

Guild_Ready :: struct {
	id:         Snowflake,
	properties: Guild,
	roles:      [dynamic]Guild_Role,
	channels:   [dynamic]Channel,
}

Relationship :: struct {
	id:   Snowflake,
	type: Relationship_Type,
}

Relationship_Type :: enum u8 {
	Friend           = 1,
	Blocked          = 2,
	Incoming_Request = 3,
	Outgoing_Request = 4,
}

Presence :: struct {
	user:          Partial_User,
	status:        string, // online, idle, dnd or offline
	mobile:        bool,
	afk:           bool, // Whether every one of the user's sessions is away, always false when mobile is true
	custom_status: Maybe(Custom_Status), // The user's custom status, null when offline
	guild_id:      Snowflake, // Optional
}

Custom_Status :: struct {
	text:           Maybe(string),
	expires_at:     ISO8601,
	emoji_id:       Maybe(Snowflake),
	emoji_name:     Maybe(string),
	emoji_animated: bool,
}

Session_Presence :: struct {
	session_id: string,
	status:     string, // online, idle, dnd or offline
	afk:        bool,
	mobile:     bool,
}

Read_State :: struct {
	id:                 Snowflake,
	mention_count:      int,
	last_message_id:    Snowflake,
	last_pin_timestamp: ISO8601,
	version:            string,
	flags:              bit_set[Read_State_Flag],
}

Read_State_Flag :: enum u8 {
	Is_Guild_Channel,
	Is_Thread,
}

Sticker_Animation_Setting :: enum u8 {
	Always_Animate,
	Animate_On_Interaction,
	Never_Animate,
}

User_Settings :: struct {
	status:                                              string,
	status_resets_at:                                    ISO8601,
	status_resets_to:                                    string,
	theme:                                               string,
	locale:                                              string,
	regional_format:                                     string,
	restricted_guilds:                                   [dynamic]Snowflake,
	bot_restricted_guilds:                               [dynamic]Snowflake,
	default_guilds_restricted:                           bool,
	bot_default_guilds_restricted:                       bool,
	inline_attachment_media:                             bool,
	inline_embed_media:                                  bool,
	gif_auto_play:                                       bool,
	render_embeds:                                       bool,
	render_reactions:                                    bool,
	animate_emoji:                                       bool,
	animate_stickers:                                    int,
	render_spoilers:                                     int,
	message_display_compact:                             bool,
	flags:                                               int,
	friend_source_flags:                                 int,
	incoming_call_flags:                                 int,
	group_dm_add_permission_flags:                       int,
	guild_folders:                                       [dynamic]Guild_Folder,
	custom_status:                                       Custom_Status,
	afk_timeout:                                         int,
	time_format:                                         int,
	timestamp_format:                                    int,
	developer_mode:                                      bool,
	trusted_domains:                                     [dynamic]string,
	default_hide_muted_channels:                         bool,
	sensitive_content_friend_dm_filter:                  int,
	sensitive_content_non_friend_dm_filter:              int,
	sensitive_content_guild_filter:                      int,
	allow_mature_content_on_ios:                         bool,
	suppress_unprivileged_self_mentions:                 bool,
	suppress_unprivileged_self_mentions_bypass_user_ids: [dynamic]Snowflake,
	staff_dm_access_user_ids:                            [dynamic]Snowflake,
	profile_privacy:                                     int,
	privacy_setup_version:                               int,
	synced_preferences:                                  string,
	synced_preferences_base_hash:                        string,
	guild_positions:                                     [dynamic]Snowflake,
	default_share_voice_activity:                        bool,
}

User_Guild_Settings :: struct {
	guild_id:              Snowflake,
	message_notifications: int,
	muted:                 bool,
	mute_config:           Guild_Mute_Configuration,
	mobile_push:           bool,
	suppress_everyone:     bool,
	suppress_roles:        bool,
	hide_muted_channels:   bool,
	channel_overrides:     map[Snowflake]Channel_Notification_Override,
	unread_badges:         int,
	version:               int,
}

Channel_Notification_Override :: struct {
	collapsed:             bool,
	message_notifications: int,
	muted:                 bool,
	mute_config:           Guild_Mute_Configuration,
	unread_badges:         int,
	flags:                 int,
}


Notification_Level :: enum u8 {
	All_Messages,
	Only_Mentions,
	No_Messages,
	Inherit,
}

Guild_Mute_Configuration :: struct {
	end_time:             ISO8601,
	selected_time_window: int,
}

Guild_Folder :: struct {
	id:        int,
	name:      string,
	color:     int,
	flags:     int,
	icon:      string,
	guild_ids: [dynamic]Snowflake,
}

Web_Authn :: struct {
	id:           string,
	name:         string,
	created_at:   ISO8601,
	last_used_at: ISO8601,
	rp_id:        string,
}

Rtc_Region :: struct {
	id:    string,
	name:  string,
	emoji: string,
}

Meme :: struct {
	id:            Snowflake,
	user_id:       Snowflake,
	name:          string,
	alt_text:      string,
	tags:          [dynamic]string,
	attachment_id: Snowflake,
	filename:      string,
	content_type:  string,
	content_hash:  string,
	size:          int,
	width:         int,
	height:        int,
	duration:      f32,
	url:           string,
	is_gifv:       bool,
	gif_slug:      string,
	gif_provider:  string,
	media:         map[string]Gif_Media_Format,
	placeholder:   string,
	nsfw:          bool,
}

Gif_Media_Format :: struct {
	src:       string,
	proxy_src: string,
	width:     int,
	height:    int,
}

Resolved_Gif_Entry :: struct {
	url:          string,
	proxy_url:    string,
	width:        int,
	height:       int,
	media:        map[string]Gif_Media_Format,
	content_type: string,
	placeholder:  string,
}
