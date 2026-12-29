//
//  ViewController.swift
//  pwa-shell
//
//  Created by Gleb Khmyznikov on 11/15/19.
//  
//

import UIKit
import WebKit

var webView: WKWebView! = nil

class ViewController: UIViewController, WKNavigationDelegate, UIDocumentInteractionControllerDelegate {
    
    var documentController: UIDocumentInteractionController?
    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
        return self
    }
    
    @IBOutlet weak var loadingView: UIView!
    @IBOutlet weak var progressView: UIProgressView!
    @IBOutlet weak var connectionProblemView: UIImageView!
    @IBOutlet weak var webviewView: UIView!
    var toolbarView: UIToolbar!
    
    var htmlIsLoaded = false;

    var storeKitAPI: StoreKitAPI!
    
    private var themeObservation: NSKeyValueObservation?
    var currentWebViewTheme: UIUserInterfaceStyle = .unspecified
    override var preferredStatusBarStyle : UIStatusBarStyle {
        if #available(iOS 13, *), overrideStatusBar{
            if #available(iOS 15, *) {
                return .default
            } else {
                return statusBarTheme == "dark" ? .lightContent : .darkContent
            }
        }
        return .default
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        initWebView()
        initToolbarView()
        loadRootUrl()
        storeKitAPI = StoreKitAPI.init()

        NotificationCenter.default.addObserver(self, selector: #selector(self.keyboardWillHide(_:)), name: UIResponder.keyboardWillHideNotification , object: nil)

        #if STAGING
        addStagingBanner()
        #endif
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CompanioNation.webView.frame = calcWebviewFrame(webviewView: webviewView, toolbarView: nil)
    }

    #if STAGING
    // Adds an unmistakable on-screen marker so a staging build (which points at the
    // Azure staging slot for Apple IAP sandbox testing) can never be confused with a
    // production build or accidentally submitted to App Review.
    private func addStagingBanner() {
        let banner = UILabel()
        banner.text = "STAGING"
        banner.textColor = .white
        banner.backgroundColor = UIColor.systemRed.withAlphaComponent(0.85)
        banner.font = UIFont.boldSystemFont(ofSize: 11)
        banner.textAlignment = .center
        banner.translatesAutoresizingMaskIntoConstraints = false
        banner.layer.zPosition = 9999
        view.addSubview(banner)

        NSLayoutConstraint.activate([
            banner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            banner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            banner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            banner.heightAnchor.constraint(equalToConstant: 16),
        ])
    }
    #endif

    @objc func keyboardWillHide(_ notification: NSNotification) {
        CompanioNation.webView.setNeedsLayout()
    }
    
    func initWebView() {
        CompanioNation.webView = createWebView(container: webviewView, WKSMH: self, WKND: self, NSO: self, VC: self)
        webviewView.addSubview(CompanioNation.webView);
        
        CompanioNation.webView.uiDelegate = self;
        
        CompanioNation.webView.addObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress), options: .new, context: nil)

        if(pullToRefresh){
            let refreshControl = UIRefreshControl()
            refreshControl.addTarget(self, action: #selector(refreshWebView(_:)), for: UIControl.Event.valueChanged)
            CompanioNation.webView.scrollView.addSubview(refreshControl)
            CompanioNation.webView.scrollView.bounces = true
        }

        if #available(iOS 15.0, *), adaptiveUIStyle {
            themeObservation = CompanioNation.webView.observe(\.underPageBackgroundColor) { [unowned self] webView, _ in
                currentWebViewTheme = CompanioNation.webView.underPageBackgroundColor.isLight() ?? true ? .light : .dark
                self.overrideUIStyle()
            }
        }
    }

    @objc func refreshWebView(_ sender: UIRefreshControl) {
        CompanioNation.webView?.reload()
        sender.endRefreshing()
    }

    func createToolbarView() -> UIToolbar{
        let winScene = UIApplication.shared.connectedScenes.first
        let windowScene = winScene as! UIWindowScene
        var statusBarHeight = windowScene.statusBarManager?.statusBarFrame.height ?? 60
        
        #if targetEnvironment(macCatalyst)
        if (statusBarHeight == 0){
            statusBarHeight = 30
        }
        #endif
        
        let toolbarView = UIToolbar(frame: CGRect(x: 0, y: 0, width: webviewView.frame.width, height: 0))
        toolbarView.sizeToFit()
        toolbarView.frame = CGRect(x: 0, y: 0, width: webviewView.frame.width, height: toolbarView.frame.height + statusBarHeight)
//        toolbarView.autoresizingMask = [.flexibleTopMargin, .flexibleRightMargin, .flexibleWidth]
        
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let close = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(loadRootUrl))
        toolbarView.setItems([close,flex], animated: true)
        
        toolbarView.isHidden = true
        
        return toolbarView
    }
    
    func overrideUIStyle(toDefault: Bool = false) {
        if #available(iOS 15.0, *), adaptiveUIStyle {
            if (((htmlIsLoaded && !CompanioNation.webView.isHidden) || toDefault) && self.currentWebViewTheme != .unspecified) {
                UIApplication
                    .shared
                    .connectedScenes
                    .flatMap { ($0 as? UIWindowScene)?.windows ?? [] }
                    .first { $0.isKeyWindow }?.overrideUserInterfaceStyle = toDefault ? .unspecified : self.currentWebViewTheme;
            }
        }
    }
    
    func initToolbarView() {
        toolbarView =  createToolbarView()
        
        webviewView.addSubview(toolbarView)
    }
    
    @objc func loadRootUrl() {
        CompanioNation.webView.load(URLRequest(url: SceneDelegate.universalLinkToLaunch ?? rootUrl))
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!){
        htmlIsLoaded = true
        
        self.setProgress(1.0, true)
        self.animateConnectionProblem(false)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            CompanioNation.webView.isHidden = false
            self.loadingView.isHidden = true
           
            self.setProgress(0.0, false)
            
            self.overrideUIStyle()
        }
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        htmlIsLoaded = false;
        
        if (error as NSError)._code != (-999) {
            self.overrideUIStyle(toDefault: true);

            webView.isHidden = true;
            loadingView.isHidden = false;
            animateConnectionProblem(true);
            
            setProgress(0.05, true);

            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self.setProgress(0.1, true);
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self.loadRootUrl();
                }
            }
        }
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {

        if (keyPath == #keyPath(WKWebView.estimatedProgress) &&
                CompanioNation.webView.isLoading &&
                !self.loadingView.isHidden &&
                !self.htmlIsLoaded) {
                    var progress = Float(CompanioNation.webView.estimatedProgress);
                    
                    if (progress >= 0.8) { progress = 1.0; };
                    if (progress >= 0.3) { self.animateConnectionProblem(false); }
                    
                    self.setProgress(progress, true);
        }
    }
    
    func setProgress(_ progress: Float, _ animated: Bool) {
        self.progressView.setProgress(progress, animated: animated);
    }
    
    
    func animateConnectionProblem(_ show: Bool) {
        if (show) {
            self.connectionProblemView.isHidden = false;
            self.connectionProblemView.alpha = 0
            UIView.animate(withDuration: 0.7, delay: 0, options: [.repeat, .autoreverse], animations: {
                self.connectionProblemView.alpha = 1
            })
        }
        else {
            UIView.animate(withDuration: 0.3, delay: 0, options: [], animations: {
                self.connectionProblemView.alpha = 0 // Here you will get the animation you want
            }, completion: { _ in
                self.connectionProblemView.isHidden = true;
                self.connectionProblemView.layer.removeAllAnimations();
            })
        }
    }
        
    deinit {
        CompanioNation.webView.removeObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress))
    }
}

extension UIColor {
    // Check if the color is light or dark, as defined by the injected lightness threshold.
    // Some people report that 0.7 is best. I suggest to find out for yourself.
    // A nil value is returned if the lightness couldn't be determined.
    func isLight(threshold: Float = 0.5) -> Bool? {
        let originalCGColor = self.cgColor

        // Now we need to convert it to the RGB colorspace. UIColor.white / UIColor.black are greyscale and not RGB.
        // If you don't do this then you will crash when accessing components index 2 below when evaluating greyscale colors.
        let RGBCGColor = originalCGColor.converted(to: CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil)
        guard let components = RGBCGColor?.components else {
            return nil
        }
        guard components.count >= 3 else {
            return nil
        }

        let brightness = Float(((components[0] * 299) + (components[1] * 587) + (components[2] * 114)) / 1000)
        return (brightness > threshold)
    }
}

extension ViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
            case "companioNation":
                // Presence-only handler so isNativeIosApp() JS detection returns true
                break
            case "google-oauth":
                handleGoogleOAuth(message: message)
            case "open-notification-settings":
                // Deep link into this app's notification settings so a user whose
                // notifications were denied can re-enable them without hunting through
                // the Settings app.
                DispatchQueue.main.async {
                    if #available(iOS 16.0, *),
                       let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    } else if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            case "print":
                printView(webView: CompanioNation.webView)
            case "push-subscribe":
                handleSubscribeTouch(message: message)
            case "push-permission-request":
                handlePushPermission()
            case "push-permission-state":
                handlePushState()
            case "push-token":
                handleFCMToken()
            case "iap-products-request":
                Task {
                    do {
                        await storeKitAPI.fetchProducts(productIDs: message.body as! [String])
                    }
                }
            case "iap-purchase-request":
            Task {
                if let messageBody = message.body as? String {
                    // Convert the message body to Data.
                    if let data = messageBody.data(using: .utf8) {
                        do {
                            // Convert the data to a dictionary.
                            if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                                // Extract and print the productID and quantity.
                                if let productID = jsonObject["productID"] as? String {
                                    let quantity = jsonObject["quantity"] as? Int ?? 1;
                                    let userUUID = jsonObject["userUUID"] as? String ?? "00000000-0000-0000-0000-000000000000"

                                    do {
                                        try await storeKitAPI.purchaseProduct(productID: productID, quantity: quantity, userUUID: userUUID)
                                        returnPurchaseResult(state: "success")
                                    } catch StoreKitAPI.ProductError.productNotFound {
                                        returnPurchaseResult(state: "notFound")
                                    } catch StoreKitAPI.ProductError.userCanceled{
                                        returnPurchaseResult(state: "canceled")
                                    } catch {
                                        returnPurchaseResult(state: "failed")
                                    }
                                }
                                else { returnPurchaseResult(state: "failed")  }
                            }
                        } catch {
                            returnPurchaseResult(state: "failed")
                        }
                    }
                }
            }
            case "iap-restore-request":
                Task {
                    if let productID = message.body as? String {
                        do {
                            if let signedTransaction = try await storeKitAPI.restorePurchases(productID: productID) {
                                returnRestoreTransaction(jsonString: signedTransaction)
                            } else {
                                returnRestoreTransaction(jsonString: "")
                            }
                        } catch {
                            returnRestoreTransaction(jsonString: "")
                        }
                    }
                }
            case "iap-transactions-request":
                Task {
                    do {
                        await storeKitAPI.fetchActiveTransactions()
                    }
                }
              case "iap-set-uuid-request":
                  Task {
                      if let messageBody = message.body as? String {
                          // Convert the message body to Data.
                          if let data = messageBody.data(using: .utf8) {
                              do {
                                  // Convert the data to a dictionary.
                                  if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                                      // Extract and print the productID and quantity.
                                      if let userUUID = jsonObject["userUUID"] as? String {
                                          do {
                                              await storeKitAPI.listenToPurchaseIntents(userUUID: userUUID)
                                          }
                                      }
                                  }
                              }catch {
                                  print("Error parse JSON or listenToPurchaseIntents: \(error)")
                              }
                          }
                      }
                  }
            default:
                break
            }
    }
}
