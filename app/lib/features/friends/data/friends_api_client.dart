import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/config/server_config.dart';
import '../../../core/network/auth_http_executor.dart';
import '../../../core/strings/app_strings.dart';
import '../../online/data/auth_token_provider.dart';
import '../domain/friends_models.dart';

/// [FriendsErrorCode] için kullanıcıya gösterilecek Türkçe hata mesajını döner.
String friendsErrorMessageForCode(FriendsErrorCode code) {
  switch (code) {
    case FriendsErrorCode.guestFriendsUnavailable:
      return AppStrings.friendsGuestUnavailableError;
    case FriendsErrorCode.invalidFriendCode:
      return AppStrings.friendsInvalidCodeError;
    case FriendsErrorCode.friendCodeNotFound:
      return AppStrings.friendsCodeNotFoundError;
    case FriendsErrorCode.friendCodeRateLimited:
      return AppStrings.friendsCodeRateLimitedError;
    case FriendsErrorCode.cannotAddSelf:
      return AppStrings.friendsCannotAddSelfError;
    case FriendsErrorCode.friendRequestUnavailable:
      return AppStrings.friendsRequestUnavailableError;
    case FriendsErrorCode.alreadyFriends:
      return AppStrings.friendsAlreadyFriendsError;
    case FriendsErrorCode.requestPending:
      return AppStrings.friendsRequestPendingError;
    case FriendsErrorCode.requestCooldown:
      return AppStrings.friendsRequestCooldownError;
    case FriendsErrorCode.friendRequestRateLimited:
      return AppStrings.friendsRequestRateLimitedError;
    case FriendsErrorCode.outgoingRequestLimitReached:
      return AppStrings.friendsOutgoingLimitError;
    case FriendsErrorCode.incomingRequestLimitReached:
      return AppStrings.friendsIncomingLimitError;
    case FriendsErrorCode.friendLimitReached:
      return AppStrings.friendsLimitReachedError;
    case FriendsErrorCode.requestNotFound:
      return AppStrings.friendsRequestNotFoundError;
    case FriendsErrorCode.serviceUnavailable:
      return AppStrings.friendsServiceUnavailableError;
    case FriendsErrorCode.network:
      return AppStrings.friendsNetworkError;
    case FriendsErrorCode.timeout:
      return AppStrings.friendsTimeoutError;
    case FriendsErrorCode.unauthorized:
      return AppStrings.friendsUnauthorizedError;
    case FriendsErrorCode.accountDeleted:
      return AppStrings.friendsUnauthorizedError;
    case FriendsErrorCode.unknown:
      return AppStrings.friendsGenericError;
  }
}

/// [RoomInviteErrorCode] için kullanıcıya gösterilecek Türkçe hata mesajını döner.
String roomInviteErrorMessageForCode(RoomInviteErrorCode code) {
  switch (code) {
    case RoomInviteErrorCode.notFriends:
      return AppStrings.roomInviteNotFriendsError;
    case RoomInviteErrorCode.friendOffline:
      return AppStrings.roomInviteFriendOfflineError;
    case RoomInviteErrorCode.friendBusy:
      return AppStrings.roomInviteFriendBusyError;
    case RoomInviteErrorCode.roomNotActive:
      return AppStrings.roomInviteRoomNotActiveError;
    case RoomInviteErrorCode.inviteRateLimited:
      return AppStrings.roomInviteRateLimitedError;
    case RoomInviteErrorCode.inviteUnavailable:
      return AppStrings.roomInviteUnavailableError;
    case RoomInviteErrorCode.disconnected:
      return AppStrings.roomInviteDisconnectedError;
    case RoomInviteErrorCode.timeout:
      return AppStrings.roomInviteTimeoutError;
    case RoomInviteErrorCode.unknown:
      return AppStrings.friendsGenericError;
  }
}

abstract interface class FriendsApiClient {
  Future<FriendsResult<FriendsSnapshot>> getFriends();
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
  });
  Future<FriendsResult<Friend>> acceptRequest(String requestId);
  Future<FriendsResult<void>> declineRequest(String requestId);
  Future<FriendsResult<void>> cancelRequest(String requestId);
  Future<FriendsResult<void>> removeFriend(String friendUid);
}

class HttpFriendsApiClient implements FriendsApiClient {
  final AuthTokenProvider authTokenProvider;
  final HttpClient Function()? clientFactory;
  final void Function()? onAccountDeleted;
  final String? serverUrl;

  HttpFriendsApiClient({
    AuthTokenProvider? authTokenProvider,
    this.clientFactory,
    this.onAccountDeleted,
    this.serverUrl,
  }) : authTokenProvider =
            authTokenProvider ?? const FirebaseAuthTokenProvider();

  String get _baseUrl => serverUrl ?? ServerConfig.serverUrl;

  @override
  Future<FriendsResult<FriendsSnapshot>> getFriends() async {
    return _run<FriendsSnapshot>(
      method: 'GET',
      path: '/friends',
      onSuccess: (status, map) {
        if (status == 200) {
          return FriendsSuccess(FriendsSnapshot.fromJson(map));
        }
        return _mapError(status, map);
      },
    );
  }

  @override
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
  }) async {
    final hasUid = toUid != null && toUid.trim().isNotEmpty;
    final hasCode = friendCode != null && friendCode.trim().isNotEmpty;
    if ((hasUid && hasCode) || (!hasUid && !hasCode)) {
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.invalidFriendCode,
          message: friendsErrorMessageForCode(FriendsErrorCode.invalidFriendCode),
        ),
      );
    }

    final body = hasUid
        ? <String, dynamic>{'toUid': toUid.trim()}
        : <String, dynamic>{'friendCode': friendCode!.trim()};

    return _run<SendFriendRequestOutcome>(
      method: 'POST',
      path: '/friends/requests',
      jsonBody: body,
      onSuccess: (status, map) {
        if (status == 201) {
          final id = (map['id'] as String?)?.trim() ?? '';
          return FriendsSuccess(SendFriendRequestPending(id: id));
        }
        if (status == 200 && map['status'] == 'accepted') {
          final friendRaw = map['friend'];
          if (friendRaw is Map) {
            return FriendsSuccess(
              SendFriendRequestAutoAccepted(
                friend: Friend.fromJson(Map<String, dynamic>.from(friendRaw)),
              ),
            );
          }
        }
        return _mapError(status, map);
      },
    );
  }

  @override
  Future<FriendsResult<Friend>> acceptRequest(String requestId) async {
    final cleanId = requestId.trim();
    return _run<Friend>(
      method: 'POST',
      path: '/friends/requests/$cleanId/accept',
      onSuccess: (status, map) {
        if (status == 200 && map['friend'] is Map) {
          return FriendsSuccess(
            Friend.fromJson(Map<String, dynamic>.from(map['friend'] as Map)),
          );
        }
        return _mapError(status, map);
      },
    );
  }

  @override
  Future<FriendsResult<void>> declineRequest(String requestId) async {
    final cleanId = requestId.trim();
    return _run<void>(
      method: 'POST',
      path: '/friends/requests/$cleanId/decline',
      onSuccess: (status, map) {
        if (status == 200) {
          return const FriendsSuccess(null);
        }
        return _mapError(status, map);
      },
    );
  }

  @override
  Future<FriendsResult<void>> cancelRequest(String requestId) async {
    final cleanId = requestId.trim();
    return _run<void>(
      method: 'DELETE',
      path: '/friends/requests/$cleanId',
      onSuccess: (status, map) {
        if (status == 200) {
          return const FriendsSuccess(null);
        }
        return _mapError(status, map);
      },
    );
  }

  @override
  Future<FriendsResult<void>> removeFriend(String friendUid) async {
    final cleanUid = friendUid.trim();
    return _run<void>(
      method: 'DELETE',
      path: '/friends/$cleanUid',
      onSuccess: (status, map) {
        if (status == 200) {
          return const FriendsSuccess(null);
        }
        return _mapError(status, map);
      },
    );
  }

  Future<FriendsResult<T>> _run<T>({
    required String method,
    required String path,
    Map<String, dynamic>? jsonBody,
    required FriendsResult<T> Function(int statusCode, Map<String, dynamic> map)
        onSuccess,
  }) async {
    final uri = Uri.parse(ServerConfig.joinUrl(_baseUrl, path));

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: method,
        jsonBody: jsonBody,
        clientFactory: clientFactory,
      );

      if (response == null) {
        return FriendsError(
          FriendsFailure(
            code: FriendsErrorCode.network,
            message: friendsErrorMessageForCode(FriendsErrorCode.network),
          ),
        );
      }

      final decoded = _tryDecodeJsonMap(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        if (decoded == null) {
          return FriendsError(
            FriendsFailure(
              code: FriendsErrorCode.unknown,
              message: friendsErrorMessageForCode(FriendsErrorCode.unknown),
            ),
          );
        }
        return onSuccess(response.statusCode, decoded);
      }

      return _mapError<T>(response.statusCode, decoded);
    } on TimeoutException {
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.timeout,
          message: friendsErrorMessageForCode(FriendsErrorCode.timeout),
        ),
      );
    } on SocketException {
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.network,
          message: friendsErrorMessageForCode(FriendsErrorCode.network),
        ),
      );
    } catch (_) {
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.network,
          message: friendsErrorMessageForCode(FriendsErrorCode.network),
        ),
      );
    }
  }

  FriendsError<T> _mapError<T>(int statusCode, Map<String, dynamic>? decoded) {
    final serverCodeRaw = decoded?['error'] as String?;
    final retryAfter = (decoded?['retryAfterSeconds'] as num?)?.toInt();

    if (statusCode == 410 && serverCodeRaw == 'account_deleted') {
      onAccountDeleted?.call();
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.accountDeleted,
          message: friendsErrorMessageForCode(FriendsErrorCode.accountDeleted),
        ),
      );
    }

    var code = FriendsErrorCode.fromServerError(serverCodeRaw);
    if (code == FriendsErrorCode.unknown) {
      if (statusCode == 401) {
        code = FriendsErrorCode.unauthorized;
      } else if (statusCode == 403) {
        code = FriendsErrorCode.guestFriendsUnavailable;
      } else if (statusCode == 404) {
        // Eski sunucuda uç nokta yoksa (düz 404) serviceUnavailable olarak eşle
        code = FriendsErrorCode.serviceUnavailable;
      } else if (statusCode == 503 || statusCode >= 500) {
        code = FriendsErrorCode.serviceUnavailable;
      }
    }

    return FriendsError(
      FriendsFailure(
        code: code,
        message: friendsErrorMessageForCode(code),
        retryAfterSeconds: retryAfter,
      ),
    );
  }

  Map<String, dynamic>? _tryDecodeJsonMap(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, dynamic>) return parsed;
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
      return null;
    } catch (_) {
      return null;
    }
  }
}
