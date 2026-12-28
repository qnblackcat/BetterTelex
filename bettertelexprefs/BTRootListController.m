#import "BTRootListController.h"
#import "BTPrefsStore.h"
#import <Preferences/PSSpecifier.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "../BTPrefs.h"
#include <roothide.h>
#include <sys/utsname.h>

@implementation BTRootListController {
	NSArray<PSSpecifier *> *_logRows;
}

// Các nút log, chỉ hiện khi bật Debug log.
static NSArray<NSString *> *BTLogRowIDs(void) {
	return @[@"shareLog", @"clearLog"];
}

static void BTRemoveLogFiles(void) {
	NSFileManager *fm = NSFileManager.defaultManager;
	[fm removeItemAtPath:jbroot(BT_LOG_PATH) error:NULL];
	[fm removeItemAtPath:jbroot(BT_LOG_OLD_PATH) error:NULL];
}

- (NSArray *)specifiers {
	if (!_specifiers) {
		NSMutableArray *specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] mutableCopy];
		// Giữ riêng để chèn lại dưới công tắc Debug log.
		NSMutableArray *logRows = [NSMutableArray array];
		for (PSSpecifier *specifier in specifiers) {
			if ([BTLogRowIDs() containsObject:specifier.identifier])
				[logRows addObject:specifier];
		}
		_logRows = logRows;
		if (![[BTPrefsStore load][BT_KEY_DEBUG_LOG] boolValue])
			[specifiers removeObjectsInArray:logRows];
		_specifiers = specifiers;
	}
	return _specifiers;
}

- (void)setLogRowsShown:(BOOL)shown {
	BOOL listed = [self specifierForID:BTLogRowIDs().firstObject] != nil;
	if (shown && !listed)
		[self insertContiguousSpecifiers:_logRows afterSpecifierID:@"debug" animated:YES];
	else if (!shown && listed)
		[self removeContiguousSpecifiers:_logRows animated:YES];
}

static BOOL BTIsOurs(PSSpecifier *specifier) {
	return [specifier.properties[@"defaults"] isEqualToString:@"com.qn.bettertelex"]
		&& specifier.properties[@"key"] != nil;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
	if (!BTIsOurs(specifier))
		return [super readPreferenceValue:specifier];
	return [BTPrefsStore load][specifier.properties[@"key"]] ?: specifier.properties[@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
	if (!BTIsOurs(specifier)) {
		[super setPreferenceValue:value specifier:specifier];
		return;
	}
	NSString *key = specifier.properties[@"key"];
	[BTPrefsStore setObject:value forKey:key];
	if ([key isEqualToString:BT_KEY_DEBUG_LOG]) {
		[self setLogRowsShown:[value boolValue]];
		// Nút Xoá log ẩn theo nên xoá luôn.
		if (![value boolValue])
			BTRemoveLogFiles();
	}
}

- (NSString *)tweakVersion:(PSSpecifier *)specifier {
	return @BT_VERSION;
}

- (void)openURLString:(NSString *)string {
	[[UIApplication sharedApplication] openURL:[NSURL URLWithString:string] options:@{} completionHandler:nil];
}

// Ô nút mở link: thuộc tính "url" của ô trong Root.plist.
- (void)openURL:(PSSpecifier *)specifier {
	[self openURLString:specifier.properties[@"url"]];
}

- (void)openSourceCode:(PSSpecifier *)specifier { [self openURLString:@"https://github.com/qnblackcat/BetterTelex"]; }
- (void)openXKey:(PSSpecifier *)specifier { [self openURLString:@"https://github.com/xmannv/xkey"]; }
- (void)openHunspell:(PSSpecifier *)specifier { [self openURLString:@"https://github.com/1ec5/hunspell-vi"]; }
- (void)openTwitter:(PSSpecifier *)specifier { [self openURLString:@"https://x.com/t70438299"]; }

// Gộp .old (nếu có) với file hiện tại, thêm dòng đầu ghi phiên bản, iOS và đời máy.
- (void)shareDebugLog {
	NSMutableData *log = [NSMutableData data];
	for (NSString *path in @[jbroot(BT_LOG_OLD_PATH), jbroot(BT_LOG_PATH)]) {
		NSData *part = [NSData dataWithContentsOfFile:path];
		if (part)
			[log appendData:part];
	}
	if (log.length == 0) {
		[self showAlertWithTitle:@"Log trống" message:@"Gõ lại trường hợp bị lỗi rồi quay lại đây."];
		return;
	}

	struct utsname system;
	uname(&system);
	NSString *header = [NSString stringWithFormat:@"BetterTelex %@ debug log, iOS %@, %s\n", @BT_VERSION,
		[UIDevice currentDevice].systemVersion, system.machine];
	NSMutableData *data = [[header dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
	[data appendData:log];
	[self shareData:data name:@"BetterTelex-debug.log"];
}

- (void)clearDebugLog {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Xoá log?" message:nil
		preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
	[alert addAction:[UIAlertAction actionWithTitle:@"Xoá" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
		BTRemoveLogFiles();
	}]];
	[self presentViewController:alert animated:YES completion:nil];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
		preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
	[self presentViewController:alert animated:YES completion:nil];
}

- (void)importExportTapped:(PSSpecifier *)specifier {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Nhập / Xuất cài đặt" message:nil
		preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:@"Nhập cài đặt" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
		[self importSettings];
	}]];
	[alert addAction:[UIAlertAction actionWithTitle:@"Xuất cài đặt" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
		[self exportSettings];
	}]];
	[alert addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
	[self presentViewController:alert animated:YES completion:nil];
}

// File xuất ra là plist bọc toàn bộ cài đặt (cả từ điển cá nhân), kèm dấu hiệu để không nhập nhầm plist khác.
- (void)exportSettings {
	NSDictionary *backup = @{
		@"BetterTelexSettings": @1,
		@"preferences": [BTPrefsStore load]
	};

	NSError *error = nil;
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:backup format:NSPropertyListXMLFormat_v1_0
		options:0 error:&error];
	if (!data) {
		[self showAlertWithTitle:@"Xuất thất bại" message:error.localizedDescription];
		return;
	}
	[self shareData:data name:@"BetterTelex Settings.plist"];
}

- (void)shareData:(NSData *)data name:(NSString *)name {
	NSError *error = nil;
	NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
	if (![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
		[self showAlertWithTitle:@"Không chia sẻ được" message:error.localizedDescription];
		return;
	}

	UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
	share.popoverPresentationController.sourceView = self.view;
	share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds),
		CGRectGetMidY(self.view.bounds), 0, 0);
	[self presentViewController:share animated:YES completion:nil];
}

- (void)importSettings {
	UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
		initForOpeningContentTypes:@[UTTypePropertyList] asCopy:YES];
	picker.delegate = self;
	[self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
	NSData *data = [NSData dataWithContentsOfURL:urls.firstObject];
	id backup = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable
		format:NULL error:NULL] : nil;
	NSDictionary *values = [backup isKindOfClass:NSDictionary.class] ? backup[@"preferences"] : nil;
	if (![backup isKindOfClass:NSDictionary.class] || backup[@"BetterTelexSettings"] == nil
		|| ![values isKindOfClass:NSDictionary.class]) {
		[self showAlertWithTitle:@"Nhập thất bại" message:@"File này không phải bản sao lưu cài đặt BetterTelex."];
		return;
	}

	NSArray *words = values[BT_KEY_USER_WORDS];
	NSUInteger count = [words isKindOfClass:NSArray.class] ? words.count : 0;
	UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Nhập cài đặt"
		message:[NSString stringWithFormat:@"Toàn bộ cài đặt BetterTelex hiện tại, cả từ điển cá nhân, sẽ được thay bằng file này (%lu từ cá nhân). Tiếp tục?",
			(unsigned long)count]
		preferredStyle:UIAlertControllerStyleAlert];
	[confirm addAction:[UIAlertAction actionWithTitle:@"Huỷ" style:UIAlertActionStyleCancel handler:nil]];
	[confirm addAction:[UIAlertAction actionWithTitle:@"Nhập" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
		[BTPrefsStore replaceAll:values];
		[self reloadSpecifiers];
	}]];
	// Picker có thể vẫn đang đóng, nên đợi xong mới hiện hộp xác nhận.
	dispatch_async(dispatch_get_main_queue(), ^{
		[self presentViewController:confirm animated:YES completion:nil];
	});
}

@end
