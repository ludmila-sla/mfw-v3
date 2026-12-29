-module(mfw_router).

-export([dispatch/0, routes/0]).

-spec dispatch() -> cowboy_router:dispatch_rules().
dispatch() ->
    Compiled = [{Path, mfw_handler, {Module, Methods}} || {Path, Module, Methods} <- routes()],
    Extra = [{"/metrics", mfw_metrics, metrics}, {'_', mfw_handler, not_found}],
    cowboy_router:compile([{'_', Compiled ++ Extra}]).

-define(STAFF, {role, [<<"moderator">>, <<"admin">>]}).
-define(ADMIN, {role, [<<"admin">>]}).

-spec routes() -> [{string(), module(), #{binary() => {atom(), mfw_auth:access()}}}].
routes() ->
    [
        {"/v1/health", mfw_health_handler, #{<<"GET">> => {health, public}}},
        {"/v1/auth/google", mfw_account_handler, #{<<"POST">> => {login, public}}},
        {"/v1/auth/session", mfw_account_handler, #{<<"DELETE">> => {logout, session}}},
        {"/v1/me", mfw_account_handler, #{<<"GET">> => {me, session}}},
        {"/v1/me/export", mfw_privacy_handler, #{<<"GET">> => {export, session}}},
        {"/v1/me/deletion", mfw_privacy_handler, #{
            <<"POST">> => {request_deletion, session},
            <<"DELETE">> => {cancel_deletion, session}
        }},
        {"/v1/me/adult-content", mfw_account_handler, #{<<"PUT">> => {adult_content, active}}},
        {"/v1/me/phone", mfw_account_handler, #{<<"POST">> => {phone, session}}},
        {"/v1/me/phone/verify", mfw_account_handler, #{<<"POST">> => {verify, session}}},
        {"/v1/me/registration", mfw_account_handler, #{<<"POST">> => {registration, session}}},
        {"/v1/me/uploads", mfw_profile_handler, #{<<"POST">> => {upload, active}}},
        {"/v1/me/avatar", mfw_profile_handler, #{
            <<"PUT">> => {set_avatar, active}, <<"DELETE">> => {remove_avatar, active}
        }},
        {"/v1/authors/:username", mfw_profile_handler, #{<<"GET">> => {author, public}}},
        {"/v1/authors/:username/profile", mfw_profile_handler, #{
            <<"PUT">> => {update_profile, active}
        }},
        {"/v1/categories", mfw_catalog_handler, #{<<"GET">> => {categories, public}}},
        {"/v1/ads", mfw_catalog_handler, #{<<"GET">> => {ads, optional}}},
        {"/v1/books", mfw_catalog_handler, #{<<"GET">> => {books, optional}}},
        {"/v1/books/:slug", mfw_catalog_handler, #{<<"GET">> => {book, optional}}},
        {"/v1/books/:slug/chapters/:chapter", mfw_catalog_handler, #{
            <<"GET">> => {chapter, optional}
        }},
        {"/v1/books/:slug/chapters/:chapter/comments", mfw_comment_handler, #{
            <<"GET">> => {comments, optional},
            <<"POST">> => {comment, active}
        }},
        {"/v1/comments/:comment", mfw_comment_handler,
            #{<<"DELETE">> => {delete_comment, active}}},
        {"/v1/comments/:comment/like", mfw_comment_handler, #{
            <<"PUT">> => {like, active},
            <<"DELETE">> => {unlike, active}
        }},
        {"/v1/me/reading/sessions", mfw_reading_handler,
            #{<<"POST">> => {start_reading, active}}},
        {"/v1/me/reading/heartbeats", mfw_reading_handler,
            #{<<"POST">> => {heartbeat, active}}},
        {"/v1/me/offline/devices", mfw_offline_handler, #{<<"GET">> => {devices, active}}},
        {"/v1/me/offline/devices/:device", mfw_offline_handler, #{
            <<"PUT">> => {authorize, active},
            <<"DELETE">> => {remove, active}
        }},
        {"/v1/me/offline/sync", mfw_offline_handler, #{<<"POST">> => {sync, active}}},
        {"/v1/me/progress", mfw_library_handler,
            #{<<"GET">> => {progress_list, active}}},
        {"/v1/me/progress/:slug", mfw_library_handler, #{
            <<"GET">> => {progress, active},
            <<"PUT">> => {save_progress, active}
        }},
        {"/v1/me/history", mfw_library_handler,
            #{<<"GET">> => {history, active}}},
        {"/v1/me/favorites", mfw_library_handler,
            #{<<"GET">> => {favorites, active}}},
        {"/v1/me/favorites/:slug", mfw_library_handler, #{
            <<"GET">> => {favorite, active},
            <<"PUT">> => {add_favorite, active},
            <<"DELETE">> => {remove_favorite, active}
        }},
        {"/v1/me/bookmarks/:slug", mfw_library_handler,
            #{<<"GET">> => {bookmarks, active}}},
        {"/v1/me/bookmarks/:slug/:chapter/:block", mfw_library_handler, #{
            <<"PUT">> => {add_bookmark, active},
            <<"DELETE">> => {remove_bookmark, active}
        }},
        {"/v1/me/lists", mfw_library_handler, #{
            <<"GET">> => {lists, active},
            <<"POST">> => {create_list, active}
        }},
        {"/v1/me/lists/:list", mfw_library_handler, #{
            <<"PUT">> => {update_list, active},
            <<"DELETE">> => {delete_list, active}
        }},
        {"/v1/me/lists/:list/books", mfw_library_handler,
            #{<<"GET">> => {list_books, active}}},
        {"/v1/me/lists/:list/books/:slug", mfw_library_handler, #{
            <<"PUT">> => {add_to_list, active},
            <<"DELETE">> => {remove_from_list, active}
        }},
        {"/v1/lists/:list", mfw_library_handler,
            #{<<"GET">> => {shared_list, optional}}},
        {"/v1/me/notifications", mfw_activity_handler,
            #{<<"GET">> => {notifications, active}}},
        {"/v1/me/notifications/read", mfw_activity_handler,
            #{<<"POST">> => {read_notifications, active}}},
        {"/v1/me/notification-preferences", mfw_activity_handler, #{
            <<"GET">> => {preferences, active},
            <<"PUT">> => {set_preferences, active}
        }},
        {"/v1/me/feed", mfw_activity_handler, #{<<"GET">> => {feed, active}}},
        {"/v1/me/ratings/:slug", mfw_activity_handler, #{
            <<"GET">> => {rating, active},
            <<"PUT">> => {rate, active},
            <<"DELETE">> => {unrate, active}
        }},
        {"/v1/reports", mfw_report_handler, #{<<"POST">> => {report, active}}},
        {"/v1/me/cases", mfw_case_handler, #{<<"GET">> => {cases, session}}},
        {"/v1/me/cases/:case/response", mfw_case_handler, #{<<"POST">> => {respond, session}}},
        {"/v1/me/cases/:case/appeal", mfw_case_handler, #{<<"POST">> => {appeal, session}}},
        {"/v1/admin/cases", mfw_admin_handler, #{<<"GET">> => {cases, ?STAFF}}},
        {"/v1/admin/cases/:case/decision", mfw_admin_handler,
            #{<<"POST">> => {decide_case, ?STAFF}}},
        {"/v1/admin/cases/:case/appeal-decision", mfw_admin_handler,
            #{<<"POST">> => {decide_appeal, ?STAFF}}},
        {"/v1/admin/reports", mfw_admin_handler, #{<<"GET">> => {reports, ?STAFF}}},
        {"/v1/admin/reports/:report/decision", mfw_admin_handler,
            #{<<"POST">> => {decide, ?STAFF}}},
        {"/v1/admin/books/:slug/block", mfw_admin_handler, #{
            <<"PUT">> => {block, ?STAFF}, <<"DELETE">> => {unblock, ?STAFF}
        }},
        {"/v1/admin/books/:slug/age", mfw_admin_handler, #{<<"PUT">> => {revise_age, ?STAFF}}},
        {"/v1/admin/users", mfw_admin_handler, #{<<"GET">> => {users, ?ADMIN}}},
        {"/v1/admin/users/:username/suspension", mfw_admin_handler, #{
            <<"PUT">> => {suspend, ?STAFF}, <<"DELETE">> => {reinstate, ?STAFF}
        }},
        {"/v1/admin/users/:username/roles/:role", mfw_admin_handler, #{
            <<"PUT">> => {grant_role, ?ADMIN}, <<"DELETE">> => {revoke_role, ?ADMIN}
        }},
        {"/v1/admin/categories", mfw_admin_handler, #{<<"POST">> => {add_category, ?ADMIN}}},
        {"/v1/admin/categories/:name", mfw_admin_handler,
            #{<<"DELETE">> => {remove_category, ?ADMIN}}},
        {"/v1/admin/indicators", mfw_admin_handler, #{<<"GET">> => {indicators, ?ADMIN}}},
        {"/v1/admin/settings", mfw_admin_handler, #{
            <<"GET">> => {settings, ?ADMIN}, <<"PUT">> => {change_settings, ?ADMIN}
        }},
        {"/v1/admin/audit", mfw_admin_handler, #{<<"GET">> => {audit, ?ADMIN}}},
        {"/v1/authors", mfw_social_handler, #{<<"GET">> => {suggestions, optional}}},
        {"/v1/me/relations/:username", mfw_social_handler, #{<<"GET">> => {relation, active}}},
        {"/v1/me/following/:username", mfw_social_handler, #{
            <<"PUT">> => {follow, active},
            <<"DELETE">> => {unfollow, active}
        }},
        {"/v1/me/blocks", mfw_social_handler, #{<<"GET">> => {blocks, active}}},
        {"/v1/me/blocks/:username", mfw_social_handler, #{
            <<"PUT">> => {block, active},
            <<"DELETE">> => {unblock, active}
        }},
        {"/v1/me/books", mfw_studio_handler, #{
            <<"GET">> => {list, active}, <<"POST">> => {create, active}
        }},
        {"/v1/me/books/:slug", mfw_studio_handler, #{
            <<"GET">> => {show, active}, <<"PUT">> => {update, active}
        }},
        {"/v1/me/books/:slug/stats", mfw_reading_handler, #{<<"GET">> => {book_stats, active}}},
        {"/v1/me/books/:slug/archive", mfw_studio_handler, #{
            <<"PUT">> => {archive, active}, <<"DELETE">> => {unarchive, active}
        }},
        {"/v1/me/books/:slug/deletion", mfw_studio_handler, #{
            <<"PUT">> => {schedule_deletion, active}, <<"DELETE">> => {cancel_deletion, active}
        }},
        {"/v1/me/books/:slug/cover", mfw_studio_handler, #{<<"PUT">> => {cover, active}}},
        {"/v1/me/books/:slug/publish", mfw_studio_handler, #{<<"POST">> => {publish, active}}},
        {"/v1/me/books/:slug/order", mfw_studio_handler, #{<<"PUT">> => {order, active}}},
        {"/v1/me/books/:slug/chapters", mfw_studio_handler, #{<<"POST">> => {add_chapter, active}}},
        {"/v1/me/books/:slug/chapters/:chapter", mfw_studio_handler, #{
            <<"GET">> => {chapter, active},
            <<"PUT">> => {save_chapter, active},
            <<"DELETE">> => {delete_chapter, active}
        }},
        {"/v1/me/books/:slug/chapters/:chapter/publication", mfw_studio_handler, #{
            <<"PUT">> => {publish_chapter, active}, <<"DELETE">> => {unpublish_chapter, active}
        }}
    ].
