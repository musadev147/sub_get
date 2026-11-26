import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:sub_get/mock_database.dart' hide AppUser;
import 'package:sub_get/theme.dart';
import 'package:sub_get/services/auth_service.dart';
import 'package:sub_get/services/firestore_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sub_get/services/monetag_service.dart';

class WebviewTaskScreen extends StatefulWidget {
  final Campaign campaign;
  final List<Campaign>? autoPlayCampaigns;
  final int autoPlayIndex;

  const WebviewTaskScreen({
    super.key, 
    required this.campaign,
    this.autoPlayCampaigns,
    this.autoPlayIndex = 0,
  });

  @override
  State<WebviewTaskScreen> createState() => _WebviewTaskScreenState();
}

class _WebviewTaskScreenState extends State<WebviewTaskScreen> {
  late final WebViewController _controller;
  late final List<String> _playlist;
  int _currentIndex = 0;
  
  int _timeLeft = 0;
  Timer? _timer;
  bool _completed = false;
  bool _isVerifying = false;
  double _currentBalance = 0.0;
  bool _isLoading = true;
  bool _isGoogleLoggedIn = true; // Start true to prevent flashing red banner while checking
  bool _isFacebookLoggedIn = false; // Facebook must be confirmed logged in before timer runs

  bool get _isYoutubeTask {
    final type = widget.campaign.type.toLowerCase();
    final link = widget.campaign.link.toLowerCase();
    return type.contains('youtube') || link.contains('youtube.com') || link.contains('youtu.be');
  }

  bool get _isFacebookTask {
    final type = widget.campaign.type.toLowerCase();
    final link = widget.campaign.link.toLowerCase();
    return type.contains('facebook') || link.contains('facebook.com') || link.contains('fb.watch') || link.contains('fb.gg');
  }

  @override
  void initState() {
    super.initState();
    
    _playlist = (widget.campaign.links != null && widget.campaign.links!.isNotEmpty) 
        ? widget.campaign.links! 
        : [widget.campaign.link];
        
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..addJavaScriptChannel(
        'LoginChannel',
        onMessageReceived: (JavaScriptMessage message) async {
          final msg = message.message;
          if (mounted && msg == 'force_logout') {
            if (_isGoogleLoggedIn && _isYoutubeTask) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('webview_google_logged_in', false);
              setState(() {
                _isGoogleLoggedIn = false;
              });
              // Send them back to login page
              _controller.loadRequest(Uri.parse('https://accounts.google.com/ServiceLogin?continue=https://m.youtube.com'));
            }
          } else if (mounted && msg == 'facebook_logged_in') {
            if (_isFacebookTask) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('webview_facebook_logged_in', true);
              if (!_isFacebookLoggedIn) {
                setState(() {
                  _isFacebookLoggedIn = true;
                });
                final currentUrl = await _controller.currentUrl();
                if (currentUrl == null || currentUrl.contains('/login') || !currentUrl.contains('facebook.com')) {
                  _loadCurrentVideo();
                } else {
                  _timer?.cancel();
                  _startTimer();
                }
              }
            }
          } else if (mounted && msg == 'facebook_logged_out') {
            if (_isFacebookTask) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('webview_facebook_logged_in', false);
              if (_isFacebookLoggedIn) {
                setState(() {
                  _isFacebookLoggedIn = false;
                });
              }
            }
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url.trim());
            final scheme = (uri?.scheme ?? '').toLowerCase();

            // Allow standard web schemes
            if (scheme == 'http' || scheme == 'https' || scheme == 'about' || scheme == 'data') {
              return NavigationDecision.navigate;
            }

            // Block native app deep links (e.g. fb://, intent://, market://, tg://)
            // This prevents net::ERR_UNKNOWN_URL_SCHEME errors in WebView
            debugPrint('Blocked deep link scheme navigation in WebView: ${request.url}');
            return NavigationDecision.prevent;
          },
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                _isLoading = true;
              });
            }
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('WebResourceError: [${error.errorCode}] ${error.description}');
            if (mounted) {
              setState(() {
                _isLoading = false;
              });

              // Prevent net::ERR_UNKNOWN_URL_SCHEME error screen (e.g. from fb:// or intent://)
              if (error.description.contains('ERR_UNKNOWN_URL_SCHEME') || error.errorCode == -10) {
                debugPrint('Intercepted ERR_UNKNOWN_URL_SCHEME, reloading task web URL');
                final currentTaskUrl = _playlist[_currentIndex];
                _controller.loadRequest(Uri.parse(currentTaskUrl));
              }
            }
          },
          onPageFinished: (String url) async {
            if (mounted) {
              setState(() {
                _isLoading = false;
              });

              // Check if they successfully logged in and redirected back (YouTube only)
              if (_isYoutubeTask && !_isGoogleLoggedIn && (url.startsWith('https://m.youtube.com') || url.startsWith('https://www.youtube.com'))) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('webview_google_logged_in', true);
                setState(() {
                  _isGoogleLoggedIn = true;
                });
                _loadCurrentVideo(); // Load the actual task video now!
              }

              if (_isYoutubeTask) {
                // Periodically check if session expired while browsing YouTube
                _controller.runJavaScript('''
                  setInterval(function() {
                    try {
                      var isGoogleOrYoutube = window.location.hostname.includes('google.com') || window.location.hostname.includes('youtube.com') || window.location.hostname.includes('youtu.be');
                      if (isGoogleOrYoutube) {
                        var isLoggedOut = false;
                        var links = document.querySelectorAll('a');
                        for (var i = 0; i < links.length; i++) {
                          if (links[i].href.includes('ServiceLogin')) {
                            isLoggedOut = true;
                            break;
                          }
                        }
                        if (isLoggedOut) {
                          LoginChannel.postMessage('force_logout');
                        }
                      }
                    } catch(e) {}
                  }, 3000);
                ''');
              } else {
                // For non-YouTube pages (e.g. Facebook, Website), intercept click events on app scheme links
                // and prevent Facebook scripts from attempting to redirect to fb:// or intent://
                _controller.runJavaScript('''
                  try {
                    document.addEventListener('click', function(e) {
                      var el = e.target.closest('a');
                      if (el && el.href) {
                        var h = el.href.toLowerCase();
                        if (h.startsWith('fb:') || h.startsWith('intent:') || h.startsWith('market:')) {
                          e.preventDefault();
                          e.stopPropagation();
                        }
                      }
                    }, true);

                    var origAssign = window.location.assign;
                    window.location.assign = function(url) {
                      if (typeof url === 'string' && (url.startsWith('fb:') || url.startsWith('intent:') || url.startsWith('market:'))) {
                        return;
                      }
                      if (origAssign) origAssign.apply(window.location, arguments);
                    };

                    var origReplace = window.location.replace;
                    window.location.replace = function(url) {
                      if (typeof url === 'string' && (url.startsWith('fb:') || url.startsWith('intent:') || url.startsWith('market:'))) {
                        return;
                      }
                      if (origReplace) origReplace.apply(window.location, arguments);
                    };
                  } catch(e) {}
                ''');

                if (_isFacebookTask) {
                  _controller.runJavaScript('''
                    (function() {
                      try {
                        function checkFbAuth() {
                          try {
                            var url = (window.location.href || '').toLowerCase();
                            var path = (window.location.pathname || '').toLowerCase();

                            // 1. Explicit login, checkpoint, or consent URLs
                            var isLoginUrl = path.indexOf('/login') !== -1 || 
                                             path.indexOf('/checkpoint') !== -1 || 
                                             url.indexOf('login_attempt') !== -1 ||
                                             url.indexOf('next=') !== -1;

                            // 2. Presence of login form inputs or submit buttons
                            var hasPasswordInput = document.querySelector('input[type="password"], input[name="pass"]') !== null;
                            var hasEmailInput = document.querySelector('input[name="email"], input[id="m_login_email"]') !== null;
                            var hasLoginSubmit = document.querySelector('button[name="login"], [data-sigil="m_login_button"], button#loginbutton') !== null;

                            // 3. Check for ANY "Log In" / "Login" links or buttons visible
                            var hasLoginLinkOrBtn = false;
                            var clickables = document.querySelectorAll('a, button, [role="button"], span');
                            for (var i = 0; i < clickables.length; i++) {
                              var el = clickables[i];
                              if (el.href) {
                                var h = el.href.toLowerCase();
                                if (h.indexOf('/login') !== -1 || h.indexOf('login_attempt') !== -1) {
                                  hasLoginLinkOrBtn = true;
                                  break;
                                }
                              }
                              if (el.children.length === 0 && el.innerText) {
                                var txt = el.innerText.trim().toLowerCase();
                                if (txt === 'log in' || txt === 'login' || txt === 'লগ ইন' || txt === 'log into facebook' || txt === 'log in to facebook') {
                                  hasLoginLinkOrBtn = true;
                                  break;
                                }
                              }
                            }

                            // 4. Check for login prompt modal or "Get the full experience" popup
                            var bodyText = (document.body ? document.body.innerText.toLowerCase() : '');
                            var hasLoginPromptModal = bodyText.indexOf('get the full experience') !== -1 || 
                                                      bodyText.indexOf('log in to see more') !== -1 ||
                                                      bodyText.indexOf('see what people are loving') !== -1 ||
                                                      bodyText.indexOf('log into facebook') !== -1;

                            // 5. Check Facebook internal modules (CurrentUserInitialData, Env)
                            var fbModuleLoggedOut = false;
                            try {
                              if (window.require) {
                                var cuid = window.require('CurrentUserInitialData');
                                if (cuid && (cuid.USER_ID === '0' || cuid.USER_ID === 0 || !cuid.USER_ID)) {
                                  fbModuleLoggedOut = true;
                                }
                                var env = window.require('Env');
                                if (env && (env.user === '0' || env.user === 0 || !env.user)) {
                                  fbModuleLoggedOut = true;
                                }
                              }
                            } catch(e) {}

                            // If ANY of these is true, the user is DEFINITELY LOGGED OUT
                            if (isLoginUrl || hasPasswordInput || (hasEmailInput && hasLoginSubmit) || hasLoginLinkOrBtn || hasLoginPromptModal || fbModuleLoggedOut) {
                              LoginChannel.postMessage('facebook_logged_out');
                              return;
                            }

                            // 6. Positive proof of logged in session
                            var hasCUser = (document.cookie && document.cookie.indexOf('c_user=') !== -1);
                            var hasFbUserModule = false;
                            try {
                              if (window.require) {
                                var cuid2 = window.require('CurrentUserInitialData');
                                if (cuid2 && cuid2.USER_ID && cuid2.USER_ID !== '0' && cuid2.USER_ID !== 0) {
                                  hasFbUserModule = true;
                                }
                                var env2 = window.require('Env');
                                if (env2 && env2.user && env2.user !== '0' && env2.user !== 0) {
                                  hasFbUserModule = true;
                                }
                              }
                            } catch(e) {}

                            var hasAuthNav = document.querySelector(
                              'a[href*="/messages/"], ' +
                              'a[href*="/notifications/"], ' +
                              'a[href*="/bookmarks/"], ' +
                              'a[href*="/me/"], ' +
                              '[aria-label*="Messenger" i], ' +
                              '[aria-label*="Notifications" i], ' +
                              '[aria-label*="Facebook menu" i], ' +
                              '[aria-label*="your profile" i], ' +
                              '#feed, #m_newsfeed_stream, [data-sigil="m-feed-composer"]'
                            ) !== null;

                            if (hasCUser || hasFbUserModule || hasAuthNav) {
                              LoginChannel.postMessage('facebook_logged_in');
                            } else {
                              LoginChannel.postMessage('facebook_logged_out');
                            }
                          } catch(err) {}
                        }
                        setInterval(checkFbAuth, 1000);
                        checkFbAuth();
                      } catch(e) {}
                    })();
                  ''');
                }
              }
            }
          },
        ),
      );

    _checkInitialLoginState();
    _fetchBalance();
  }

  Future<void> _checkInitialLoginState() async {
    final prefs = await SharedPreferences.getInstance();

    if (_isYoutubeTask) {
      bool isLogged = prefs.getBool('webview_google_logged_in') ?? false;
      if (mounted) {
        setState(() {
          _isGoogleLoggedIn = isLogged;
        });
        if (!isLogged) {
          // Force them to the Google Login page first.
          _controller.loadRequest(Uri.parse('https://accounts.google.com/ServiceLogin?continue=https://m.youtube.com'));
        } else {
          // Already logged in, load the task video
          _loadCurrentVideo();
        }
      }
      return;
    }

    if (_isFacebookTask) {
      bool isFbLogged = prefs.getBool('webview_facebook_logged_in') ?? false;
      if (mounted) {
        setState(() {
          // Never assume logged in without verification; start paused
          _isFacebookLoggedIn = false;
        });
        if (!isFbLogged) {
          // Force Facebook Login page first
          _timer?.cancel();
          _controller.loadRequest(Uri.parse('https://m.facebook.com/login/'));
        } else {
          // Load task video; onPageFinished script will verify live if session is active
          _loadCurrentVideo();
        }
      }
      return;
    }

    _loadCurrentVideo();
  }

  void _advanceOrCompleteTask() {
    if (!mounted) return;
    if (_currentIndex < _playlist.length - 1) {
      _currentIndex++;
      _loadCurrentVideo();
    } else if (!_completed) {
      _completeTask();
    }
  }

  void _showAdAndComplete() {
    _timer?.cancel();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => MonetagAdDialog(
        onFinished: () {
          _advanceOrCompleteTask();
        },
      ),
    );
  }

  void _loadCurrentVideo() {
    setState(() {
      _timeLeft = widget.campaign.stayTime;
      _isLoading = true;
    });
    
    String urlStr = _playlist[_currentIndex];

    // Convert Facebook URLs to mobile web URLs to prevent desktop redirect to native fb:// scheme
    if (urlStr.contains('www.facebook.com')) {
      urlStr = urlStr.replaceFirst('www.facebook.com', 'm.facebook.com');
    } else if (urlStr.startsWith('https://facebook.com')) {
      urlStr = urlStr.replaceFirst('https://facebook.com', 'https://m.facebook.com');
    } else if (urlStr.startsWith('http://facebook.com')) {
      urlStr = urlStr.replaceFirst('http://facebook.com', 'https://m.facebook.com');
    }

    // Auto-play the video if it's youtube by appending autoplay=1, ONLY if logged in
    if (urlStr.contains('youtube.com') || urlStr.contains('youtu.be')) {
      if (_isGoogleLoggedIn) {
        if (urlStr.contains('?')) {
          urlStr += '&autoplay=1&mute=1';
        } else {
          urlStr += '?autoplay=1&mute=1';
        }
      }
    }

    _controller.loadRequest(Uri.parse(urlStr));

    _timer?.cancel();
    _startTimer();
  }

  void _fetchBalance() async {
    final user = await AuthService().getUser();
    if (user != null && mounted) {
      setState(() {
        _currentBalance = user.coin;
      });
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_isYoutubeTask && !_isGoogleLoggedIn) return; // Pause timer only for YouTube task if not logged in
      if (_isFacebookTask && !_isFacebookLoggedIn) return; // Pause timer for Facebook task if not logged in
      
      if (_timeLeft > 0) {
        setState(() {
          _timeLeft--;
        });
      } else {
        _timer?.cancel();
        
        String currentUrl = _playlist[_currentIndex];
        bool isYoutube = currentUrl.contains('youtube.com') || currentUrl.contains('youtu.be');
        
        if (isYoutube) {
          // Auto-click subscribe and like button in the webview when time is up
          _controller.runJavaScript('''
            try {
              // Subscribe
              var subBtn = document.querySelector('ytm-subscribe-button-renderer button') || 
                           document.querySelector('.yt-spec-button-shape-next--filled') || 
                           document.querySelector('[aria-label*="Subscribe"]') ||
                           document.querySelector('ytd-subscribe-button-renderer button');
              if (subBtn) {
                subBtn.click();
              }
              
              // Like
              var likeBtn = document.querySelector('like-button-view-model button') ||
                            document.querySelector('ytm-segmented-like-dislike-button-renderer button') ||
                            document.querySelector('ytd-menu-renderer ytd-toggle-button-renderer button') ||
                            document.querySelector('button[aria-label^="Like this video" i]') ||
                            document.querySelector('button[aria-label*="Like" i]');
              if (likeBtn && likeBtn.getAttribute('aria-pressed') !== 'true') {
                likeBtn.click();
              }
            } catch(e) {}
          ''');

          // Wait a little bit for the subscribe action to register before completing or navigating
          Future.delayed(const Duration(seconds: 2), () {
            _advanceOrCompleteTask();
          });
        } else {
           // Website task time is up, show ad then auto advance to next task
          if (mounted) {
            setState(() {});
            _showAdAndComplete();
          }
        }
      }
    });
  }

  Future<void> _completeTask() async {
    setState(() {
      _completed = true;
      _isVerifying = true;
    });

    final userId = AuthService().currentUserId;
    if (userId != null) {
      final success = await FirestoreService().completeTask(widget.campaign, userId);
      if (mounted) {
        setState(() {
          _isVerifying = false;
        });
        if (success) {
          if (widget.autoPlayCampaigns != null && widget.autoPlayIndex < widget.autoPlayCampaigns!.length - 1) {
             ScaffoldMessenger.of(context).showSnackBar(
               SnackBar(content: Text('Task Completed! Earned +${widget.campaign.rewardCoin} Cent. Starting next task...'), backgroundColor: Colors.green),
             );
             Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                   builder: (context) => WebviewTaskScreen(
                      campaign: widget.autoPlayCampaigns![widget.autoPlayIndex + 1],
                      autoPlayCampaigns: widget.autoPlayCampaigns,
                      autoPlayIndex: widget.autoPlayIndex + 1,
                   ),
                ),
             );
           } else {
             bool isAutoPlayEnd = widget.autoPlayCampaigns != null;
             showDialog(
               context: context,
               barrierDismissible: false,
               builder: (dialogContext) => AlertDialog(
                 backgroundColor: AppTheme.cardBg,
                 shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                 title: Column(
                   children: [
                     const Icon(Icons.check_circle, color: AppTheme.secondary, size: 60),
                     const SizedBox(height: 16),
                     Text(isAutoPlayEnd ? 'Auto Work Complete!' : 'Task Completed!'),
                   ],
                 ),
                 content: Text(
                   isAutoPlayEnd 
                     ? 'You have successfully completed all available tasks in this category!'
                     : 'You watched the video and earned +${widget.campaign.rewardCoin} Cent (0.3¢).',
                   textAlign: TextAlign.center,
                 ),
                 actions: [
                   Center(
                     child: ElevatedButton(
                       onPressed: () {
                         Navigator.pop(dialogContext);
                         Navigator.pop(context, true);
                       },
                       style: ElevatedButton.styleFrom(
                         backgroundColor: AppTheme.secondary,
                         padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                       ),
                       child: const Text('Great!'),
                     ),
                   ),
                 ],
               ),
             );
             // Auto-dismiss the dialog after 3 seconds
             Future.delayed(const Duration(seconds: 3), () {
               if (mounted) {
                 Navigator.pop(context); // Close dialog
                 Navigator.pop(context, true); // Go back to previous screen
               }
             });
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Verification failed or already completed.')),
          );
          Navigator.pop(context, false);
        }
      }
    }
  }

  Future<bool> _onWillPop() async {
    if (!_completed) {
      final shouldPop = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.cardBg,
          title: const Text('Cancel Task?'),
          content: const Text('If you leave now, you will lose your progress and not earn any coins for this task.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep Watching', style: TextStyle(color: AppTheme.secondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('Leave', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      return shouldPop ?? false;
    }
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String currentUrl = _playlist[_currentIndex];
    final parsedUri = Uri.tryParse(currentUrl);
    final domain = (parsedUri != null && parsedUri.host.isNotEmpty)
        ? parsedUri.host.replaceFirst('www.', '')
        : currentUrl;

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: const Color(0xFF1E1E1E), // Dark app background
        body: SafeArea(
          child: Column(
            children: [
              // Browser-like Header
              Container(
                color: const Color(0xFF2D2D2D), // Dark grey browser bar
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.home_outlined, color: Colors.white70),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF404040), // Address bar background
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline, color: Colors.white54, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                domain,
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, color: Colors.white70),
                      onPressed: () {
                        _controller.reload();
                      },
                    ),
                  ],
                ),
              ),
              // WebView Area
              Expanded(
                child: Stack(
                  children: [
                    WebViewWidget(controller: _controller),
                    if ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: () {
                            if (_isFacebookTask) {
                              _controller.loadRequest(Uri.parse('https://m.facebook.com/login/'));
                            } else if (_isYoutubeTask) {
                              _controller.loadRequest(Uri.parse('https://accounts.google.com/ServiceLogin?continue=https://m.youtube.com'));
                            }
                          },
                          child: Container(
                            color: Colors.redAccent,
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.login, color: Colors.white, size: 18),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _isFacebookTask
                                        ? 'Facebook-এ লগইন করুন। লগইন ছাড়া টাইম কাউন্ট হবে না।'
                                        : 'Please sign in to your Google account to continue and start the timer.',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (!(currentUrl.contains('youtube.com') || currentUrl.contains('youtu.be')) && _timeLeft == 0)
                      Positioned(
                        bottom: 24,
                        right: 24,
                        child: FloatingActionButton.extended(
                          onPressed: _showAdAndComplete,
                          backgroundColor: AppTheme.secondary,
                          icon: const Icon(Icons.remove_red_eye),
                          label: const Text('See More', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    if (_isLoading)
                      const Center(
                        child: CircularProgressIndicator(color: AppTheme.secondary),
                      ),
                    if (_isVerifying)
                      Container(
                        color: Colors.black.withOpacity(0.7),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(color: AppTheme.secondary),
                              SizedBox(height: 16),
                              Text(
                                'Verifying Completion...',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Bottom UI (Matches User's Provided Image)
              Container(
                color: const Color(0xFFF5F5F5), // Light background for the bottom bar
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top row of the bottom bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          const Text('Autoplay', style: TextStyle(color: Colors.black87, fontSize: 14)),
                          const SizedBox(width: 8),
                          // Custom toggle visual
                          Container(
                            width: 36,
                            height: 20,
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                width: 16,
                                height: 16,
                                margin: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (currentUrl.contains('youtube.com') || currentUrl.contains('youtu.be')) ...[
                            Icon(Icons.thumb_up_alt_outlined, color: _timeLeft == 0 ? Colors.green : Colors.redAccent, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              _timeLeft == 0 ? 'LIKED & SUBSCRIBED' : 'LIKE & SUBSCRIBE',
                              style: TextStyle(color: _timeLeft == 0 ? Colors.green : Colors.black, fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            const SizedBox(width: 12),
                          ],
                          const Icon(Icons.monetization_on, color: Colors.amber, size: 20),
                          const SizedBox(width: 4),
                          Text(
                            '+${widget.campaign.rewardCoin}¢',
                            style: const TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1, color: Colors.grey.withOpacity(0.3)),
                    // Bottom row of the bottom bar (Coins and Time)
                    Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  _currentBalance.toStringAsFixed(2),
                                  style: const TextStyle(color: Colors.black, fontSize: 22, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(width: 4),
                                const Text(
                                  '¢',
                                  style: TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Container(width: 2, height: 40, color: Colors.redAccent),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                                      ? 'PAUSED'
                                      : '$_timeLeft',
                                  style: TextStyle(
                                    color: ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                                        ? Colors.redAccent
                                        : Colors.black,
                                    fontSize: ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                                        ? 18
                                        : 24,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                                      ? '(Login required)'
                                      : 'seconds',
                                  style: TextStyle(
                                    color: ((_isYoutubeTask && !_isGoogleLoggedIn) || (_isFacebookTask && !_isFacebookLoggedIn))
                                        ? Colors.redAccent
                                        : Colors.black54,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MonetagAdDialog extends StatefulWidget {
  final VoidCallback onFinished;
  const MonetagAdDialog({super.key, required this.onFinished});

  @override
  State<MonetagAdDialog> createState() => _MonetagAdDialogState();
}

class _MonetagAdDialogState extends State<MonetagAdDialog> {
  WebViewController? _adController;
  int _adCountdown = 10;
  Timer? _timer;
  Timer? _fallbackTimer;
  bool _adLoaded = false;
  bool _isTimerRunning = false;
  String _adUrl = MonetagService.defaultDirectLink;

  @override
  void initState() {
    super.initState();
    _initAd();
  }

  void _initAd() async {
    _adUrl = await MonetagService.getDirectLink();
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted && !_isTimerRunning) {
              setState(() => _adLoaded = true);
              _startCountdownTimer();
            }
          },
          onWebResourceError: (error) {
            debugPrint('Monetag ad error: ${error.description}');
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null && !['http', 'https'].contains(uri.scheme)) {
              MonetagService.openDirectLink(context: context);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(_adUrl));

    if (mounted) {
      setState(() {
        _adController = ctrl;
      });
    }

    // Safety fallback: If internet is slow and ad doesn't trigger onPageFinished within 10s,
    // start countdown anyway so user never gets stuck.
    _fallbackTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !_isTimerRunning) {
        setState(() => _adLoaded = true);
        _startCountdownTimer();
      }
    });
  }

  void _startCountdownTimer() {
    if (_isTimerRunning) return;
    _isTimerRunning = true;
    _fallbackTimer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_adCountdown > 1) {
        setState(() => _adCountdown--);
      } else {
        timer.cancel();
        Navigator.pop(context); // Close dialog
        widget.onFinished(); // Claim reward / advance
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fallbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: Container(
        width: double.infinity,
        height: screenHeight * 0.78,
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // Top Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8).withOpacity(0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.monetization_on_rounded,
                    color: Color(0xFF38BDF8),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Monetag Sponsor Ad',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                if (!_isTimerRunning)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF38BDF8).withOpacity(0.35),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF38BDF8),
                          ),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'অ্যাড লোড হচ্ছে...',
                          style: TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withOpacity(0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF22C55E).withOpacity(0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 13,
                          color: Color(0xFF22C55E),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_adCountdown}s পরে রিওয়ার্ড',
                          style: const TextStyle(
                            color: Color(0xFF22C55E),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // Live Monetag WebView Ad
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    if (_adController != null)
                      WebViewWidget(controller: _adController!)
                    else
                      const SizedBox.expand(),
                    if (!_adLoaded)
                      Container(
                        color: const Color(0xFF1E293B),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                color: Color(0xFF38BDF8),
                              ),
                              SizedBox(height: 12),
                              Text(
                                'Loading Monetag Ad...',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Bottom Action
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new, size: 16),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF38BDF8),
                  side: const BorderSide(color: Color(0xFF38BDF8)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () =>
                    MonetagService.openDirectLink(context: context),
                label: const Text(
                  'Open in Browser (অফারটি বড় করে দেখুন)',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
