// BetterTelex — sửa lỗi Telex của bàn phím tiếng Việt iOS.
//
// TIKeyboardInputManager_vi (TextInput_vi.bundle, chạy trong daemon kbd) giữ 2 dạng chuỗi:
//   - internal: chuỗi phím đã bấm, vd "wwhat"
//   - external: chữ hiển thị, = internalStringToExternal(internal) qua Unikey, vd "what"
//
// 1. Gõ lại vào từ đã chốt: iOS dựng lại internal từ chữ hiển thị bằng decomposeTelex: (iOS 27: decomposeString:), vốn không phải hàm
//    ngược của Unikey ("what" -> "what" -> Unikey ra "ưhat"). Hook decomposeTelex: dựng lại từng ký tự,
//    dùng phím thoát của Telex (gõ đúp, vd "ww" -> "w") cho ký tự bị Unikey biến đổi ngoài ý muốn.
// 2. Khôi phục từ không phải tiếng Việt (iOS 15+): Unikey của iOS đã tự bỏ qua từ sai luật ghép vần ("inters"),
//    nhưng "does" vẫn ra "doé". Khi chốt từ bằng " ", "," hoặc ".", từ có dấu mà không có trong từ điển thì bật
//    compositionDisabled trước khi iOS chốt: internalStringToExternal: trả nguyên chuỗi phím, iOS tự thay "é" bằng "es".
// 3. Telex đơn giản: "w" đứng một mình giữ là "w".
// 4. Xoá không đổi dấu: xoá một chữ thì xoá luôn phím thoát của nó ("does" -> "doe", không phải "doé").
//

// Log chẩn đoán xem BTLog.h; cài đặt BTSettings.h; từ điển và quyết định khôi phục BTDictionary.h; Telex đơn giản BTTelex.h.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <unistd.h>
#include "BTLog.h"
#include "BTSettings.h"
#include "BTDictionary.h"
#include "BTTelex.h"
#include "BTPrefs.h"

@interface TIKeyboardInputManager_vi : NSObject
- (NSString *)decomposeTelex:(NSString *)external; // đến iOS 26
- (NSString *)decomposeString:(NSString *)external; // iOS 27, thay decomposeTelex:, dùng chung cho cả VNI
- (NSString *)internalStringToExternal:(NSString *)internal;
- (NSString *)internalStringToExternal:(NSString *)internal ignoreCompositionDisabled:(BOOL)ignore;
// Kế thừa từ TIKeyboardInputManager. inputString là chữ hiển thị của từ đang gõ, vd "doé".
- (NSString *)inputString;
// Vị trí con trỏ tính theo chữ hiển thị.
- (unsigned int)inputIndex;
- (BOOL)compositionDisabled;
- (void)setCompositionDisabled:(BOOL)disabled;
// 0 = Telex; lớp con VNI trả 2, VIQR trả 3.
- (int)vietnameseType;
@end

#pragma mark - Dựng lại chuỗi phím

// Từ dài hơn mức này thì bỏ qua, giữ nguyên hành vi gốc (thuật toán dựng lại là O(n^2) lần gọi Unikey).
static const NSUInteger kBTMaxWordLength = 48;

// Phím đang xử lý trong addInput:. iOS cũng chuyển chính phím vừa bấm qua decomposeTelex:,
// mà phím bấm luôn là phím Telex thật — không được biến nó thành phím thoát ("w" -> "ww").
static NSString *gBTTypingKey;

// Đang trong deleteFromInput:. Khi xoá giữa lúc gõ, iOS đổi chữ cuối cùng ngược ra phím qua decomposeTelex: rồi
// xoá đúng chừng ấy phím (RE iOS 17.1). "w" dựng lại thành "ww" sẽ làm xoá 2 chữ một lúc, nên giữ kết quả gốc.
static BOOL gBTDeleting;
// Xoá không đổi dấu (gBTDeleteEscaped): chuỗi phím trước khi xoá, là chuỗi đầu tiên deleteFromInput: đưa vào
// internalStringToExternal: (RE iOS 16.3 đến 26.1 giống nhau, đã chạy thử iOS 27). Cần nhóm BTConvert để bắt.
static NSString *gBTDeleteKeys;
static BOOL gBTCanDeleteEscaped;

// iOS 14 chỉ có internalStringToExternal:, các bản mới hơn có thêm biến thể ignoreCompositionDisabled:.
static BOOL gBTHasIgnoreVariant;

// iOS 14 (experimental): internalStringToExternal: trả nguyên chuỗi phím khi compositionDisabled bật,
// nên lúc đó không kiểm tra khứ hồi được. Đọc thẳng ivar m_compositionDisabled bằng MSHookIvar (chỉ khi ivar có thật, kiểu BOOL).
static BOOL gBTHasCompositionIvar;

// Chạy Unikey trên chuỗi phím, bỏ qua compositionDisabled vì decomposeTelex: chỉ được gọi khi đang compose.
static NSString *BTCompose(TIKeyboardInputManager_vi *im, NSString *internal) {
	if (gBTHasIgnoreVariant)
		return [im internalStringToExternal:internal ignoreCompositionDisabled:YES];
	return [im internalStringToExternal:internal];
}

// BTCompose có cho ra đúng kết quả Unikey không. Không chắc thì trả NO để tweak không can thiệp.
// Định nghĩa nằm sau %hook đầu tiên vì Logos chỉ chèn <substrate.h> (MSHookIvar) từ chỗ đó.
static BOOL BTCanCompose(TIKeyboardInputManager_vi *im);

#pragma mark - Khôi phục từ không phải tiếng Việt

// Đã kiểm chứng trên máy iOS 17; RE iOS 16.3 giống hệt. iOS 15.0 đã RE nhưng chưa test trên máy: dùng chế độ ivar
// (gBTRestoreViaIvar). iOS 14 trở xuống hoặc thiếu method thì tắt.
static BOOL gBTCanRestore;

// iOS 15.0 không có compositionDisabled/setCompositionDisabled: (RE TextInput_vi 19A346), chỉ có ivar m_compositionDisabled,
// và addInput: ghi đè ivar này ngay đầu hàm (= "đang sửa giữa từ") nên đặt trước %orig không có tác dụng.
// Chế độ ivar: đặt gBTRestoring trong addInput:, các hàm chuyển đổi chuỗi phím <-> chữ tự ép ivar bật rồi gọi %orig.
static BOOL gBTRestoreViaIvar;
static BOOL gBTRestoring;
// inputString có thể gồm cả các từ trước ("ư doé", thấy trên iOS 27). compositionDisabled trả cả cụm về phím gốc
// ("uw does"), nên trong lúc khôi phục hook internalStringToExternal: chỉ để nguyên phím phần sau khoảng trắng thứ
// gBTKeepSpaces. 0 = chỉ có một từ. Cần nhóm BTConvert (gBTCanKeepWords); không có thì cụm nhiều từ không khôi phục.
static NSUInteger gBTKeepSpaces;
static BOOL gBTCanKeepWords;

// Vị trí ngay sau khoảng trắng thứ count, NSNotFound nếu không đủ.
static NSUInteger BTIndexAfterSpaces(NSString *text, NSUInteger count) {
	NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
	NSUInteger i = 0;
	for (; i < text.length && count; i++) {
		if ([spaces characterIsMember:[text characterAtIndex:i]])
			count--;
	}
	return count ? NSNotFound : i;
}

static NSUInteger BTCountSpaces(NSString *text) {
	NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
	NSUInteger count = 0;
	for (NSUInteger i = 0; i < text.length; i++) {
		if ([spaces characterIsMember:[text characterAtIndex:i]])
			count++;
	}
	return count;
}

static BOOL BTIsCompositionDisabled(TIKeyboardInputManager_vi *im);
static void BTSetIvarDisabled(TIKeyboardInputManager_vi *im, BOOL disabled);

// ch là chữ iOS sắp xoá. Trả về cặp phím thoát của nó ("ss" trong "doess") để iOS xoá cả cặp, nil nếu cứ xoá như gốc.
// Chỉ khi con trỏ ở cuối, xoá một phím làm phần còn lại đổi chữ, và xoá cả cặp thì giữ đúng.
static NSString *BTEscapedKeysToDelete(TIKeyboardInputManager_vi *im, NSString *ch) {
	NSString *keys = gBTDeleteKeys;
	if (!gBTDeleteEscaped || !gBTCanDeleteEscaped || ch.length != 1 || keys.length < 2 || BTIsCompositionDisabled(im))
		return nil;
	NSString *pair = [keys substringFromIndex:keys.length - 2];
	if ([pair caseInsensitiveCompare:[ch stringByAppendingString:ch]] != NSOrderedSame)
		return nil;
	NSString *shown = BTCompose(im, keys);
	if (![shown hasSuffix:ch] || [im inputIndex] != shown.length)
		return nil;
	NSString *rest = [shown substringToIndex:shown.length - 1];
	if ([(BTCompose(im, [keys substringToIndex:keys.length - 1]) ?: @"") isEqualToString:rest])
		return nil;
	NSString *without = keys.length == 2 ? @"" : BTCompose(im, [keys substringToIndex:keys.length - 2]);
	return [without isEqualToString:rest] ? pair : nil;
}

// Thân chung của hook decomposeTelex: và decomposeString:. decompose là hàm gốc của iOS.
static NSString *BTRebuildKeys(TIKeyboardInputManager_vi *self, NSString *external, NSString *(^decompose)(NSString *)) {
	NSString *internal = decompose(external);
	BTLogf(@"decompose: %@ -> %@", external, internal);
	if (!internal || external.length == 0 || external.length > kBTMaxWordLength || !gBTEnabled)
		return internal;

	// Đang chuyển phím vừa bấm, không phải dựng lại từ đã chốt: giữ hành vi gốc.
	if (gBTTypingKey && [external isEqualToString:gBTTypingKey])
		return internal;

	// Phím xoá hỏi về đúng một chữ (xem gBTDeleting): giữ hành vi gốc để xoá một chữ là một phím,
	// trừ khi bật "Xoá không đổi dấu" và chữ đó là cặp phím thoát.
	if (gBTDeleting && [external rangeOfComposedCharacterSequenceAtIndex:0].length == external.length) {
		NSString *pair = BTEscapedKeysToDelete(self, external);
		if (pair)
			BTLogf(@"xoá cả phím thoát: %@ trong %@", pair, gBTDeleteKeys);
		return pair ?: internal;
	}

	// iOS 14: đang compositionDisabled (hoặc không đọc được cờ) thì không kiểm tra được, giữ hành vi gốc.
	if (!BTCanCompose(self))
		return internal;

	// Chọn sẵn chữ cũ rồi gõ đè (vd chọn URL trong thanh địa chỉ Safari) làm iOS đồng bộ lại và dựng chuỗi phím
	// của "ư" thành "uw". Gõ "w" lần nữa ra "uww" -> "uw" thay vì "w". "w" cũng cho "ư" và là phím người dùng thật sự đã bấm.
	if (external.length == 1 && internal.length == 2) {
		unichar e = [external characterAtIndex:0];
		if ((e == 0x01B0 || e == 0x01AF) && [internal caseInsensitiveCompare:@"uw"] == NSOrderedSame) {
			NSString *key = e == 0x01B0 ? @"w" : @"W";
			if ([BTCompose(self, key) isEqualToString:external])
				return key;
		}
	}

	// Từ tiếng Việt bình thường ("việt" <-> "vieejt") đi khứ hồi đúng: giữ nguyên để vẫn sửa dấu được.
	if ([BTCompose(self, internal) isEqualToString:external])
		return internal;

	// Dựng lại từng ký tự, mỗi bước kiểm tra Unikey(built) == phần đầu của chữ hiển thị.
	NSMutableString *built = [NSMutableString string];
	NSUInteger i = 0;
	while (i < external.length) {
		NSRange r = [external rangeOfComposedCharacterSequenceAtIndex:i];
		NSString *ch = [external substringWithRange:r];
		NSString *target = [external substringToIndex:NSMaxRange(r)];
		NSString *decomposed = decompose(ch) ?: ch;

		// Ứng viên theo thứ tự: phím Telex của ký tự -> chính ký tự đó (bỏ qua nếu trùng) -> gõ đúp để thoát ("w" -> "ww").
		NSString *picked = nil;
		for (int k = 0; k < 3 && !picked; k++) {
			if (k == 1 && [ch isEqualToString:decomposed])
				continue;
			NSString *candidate = k == 0 ? decomposed : k == 1 ? ch : [ch stringByAppendingString:ch];
			if ([BTCompose(self, [built stringByAppendingString:candidate]) isEqualToString:target])
				picked = candidate;
		}
		// Không dựng được thì trả về kết quả gốc, coi như không can thiệp.
		if (!picked) {
			BTLogf(@"giveup external=%@ orig=%@ at=%lu", external, internal, (unsigned long)i);
			return internal;
		}
		[built appendString:picked];
		i = NSMaxRange(r);
	}

	BTLogf(@"fixed external=%@ orig=%@ new=%@", external, internal, built);
	return built;
}

%hook TIKeyboardInputManager_vi

- (NSString *)addInput:(NSString *)input flags:(unsigned int)flags point:(CGPoint)point firstDelete:(unsigned long long *)firstDelete {
	NSString *previousKey = gBTTypingKey;
	gBTTypingKey = input;

	// compositionDisabled đã bật nghĩa là đang sửa giữa từ: iOS đã giữ nguyên phím gốc, không đụng vào.
	BOOL separator = gBTCanRestore && BTIsWordSeparator(input);
	NSString *word = separator ? [self inputString] : nil;
	NSUInteger spaces = BTCountSpaces(word);
	BOOL restore = separator && !BTIsCompositionDisabled(self) && (spaces == 0 || gBTCanKeepWords)
		&& BTShouldRestore([word substringFromIndex:BTIndexAfterSpaces(word, spaces)]);
	if (separator && gBTDebugLog) {
		NSUInteger dictCount = BTSyllableCount();
		BTLogf(@"chốt từ bằng '%@': word=%@ disabled=%d dict=%lu -> restore=%d",
			input, word, BTIsCompositionDisabled(self), (unsigned long)dictCount, restore);
	}
	BOOL previousRestoring = gBTRestoring;
	NSUInteger previousSpaces = gBTKeepSpaces;
	if (restore) {
		gBTKeepSpaces = spaces;
		if (gBTRestoreViaIvar)
			gBTRestoring = YES;
		else
			[self setCompositionDisabled:YES];
	}

	NSString *result = %orig;

	if (restore) {
		gBTKeepSpaces = previousSpaces;
		if (gBTRestoreViaIvar) {
			gBTRestoring = previousRestoring;
			BTSetIvarDisabled(self, NO);
		} else if ([self compositionDisabled]) {
			// iOS chỉ tự tắt cờ sau " ": với "," và "." phải tự tắt để từ sau vẫn ghép dấu được.
			[self setCompositionDisabled:NO];
		}
	}

	gBTTypingKey = previousKey;
	return result;
}

- (NSString *)deleteFromInput:(unsigned long long *)firstDelete {
	BOOL previous = gBTDeleting;
	gBTDeleting = YES;
	gBTDeleteKeys = nil;
	NSString *result = %orig;
	gBTDeleteKeys = nil;
	gBTDeleting = previous;
	return result;
}

%end

static BOOL BTIsCompositionDisabled(TIKeyboardInputManager_vi *im) {
	if (gBTRestoreViaIvar)
		return MSHookIvar<BOOL>(im, "m_compositionDisabled");
	return [im compositionDisabled];
}

static void BTSetIvarDisabled(TIKeyboardInputManager_vi *im, BOOL disabled) {
	MSHookIvar<BOOL>(im, "m_compositionDisabled") = disabled;
}

static BOOL BTCanCompose(TIKeyboardInputManager_vi *im) {
	if (gBTHasIgnoreVariant)
		return YES;
	if (!gBTHasCompositionIvar)
		return NO;
	return !MSHookIvar<BOOL>(im, "m_compositionDisabled");
}

// Chỉ khởi tạo một trong hai nhóm, tuỳ máy có method nào.
%group BTDecomposeTelex
%hook TIKeyboardInputManager_vi

- (NSString *)decomposeTelex:(NSString *)external {
	return BTRebuildKeys(self, external, ^NSString *(NSString *text) {
		return %orig(text);
	});
}

%end
%end

%group BTDecomposeString
%hook TIKeyboardInputManager_vi

- (NSString *)decomposeString:(NSString *)external {
	// VNI cũng đi qua đây, chỉ sửa Telex.
	if ([self vietnameseType] != 0)
		return %orig;
	return BTRebuildKeys(self, external, ^NSString *(NSString *text) {
		return %orig(text);
	});
}

%end
%end

// Chế độ ivar (iOS 15.0): trong lúc gBTRestoring, ép ivar bật trước khi iOS chuyển đổi để trả nguyên chuỗi phím.
%group BTIvarRestore
%hook TIKeyboardInputManager_vi

- (NSString *)internalStringToExternal:(NSString *)internal {
	if (gBTRestoring) BTSetIvarDisabled(self, YES);
	return %orig;
}

- (NSString *)externalStringToInternal:(NSString *)external {
	if (gBTRestoring) BTSetIvarDisabled(self, YES);
	return %orig;
}

- (unsigned int)internalIndexToExternal:(unsigned int)index {
	if (gBTRestoring) BTSetIvarDisabled(self, YES);
	return %orig;
}

- (unsigned int)externalIndexToInternal:(unsigned int)index {
	if (gBTRestoring) BTSetIvarDisabled(self, YES);
	return %orig;
}

%end
%end

// Hook biến thể ignoreCompositionDisabled: nên chỉ khởi tạo khi method này có (iOS 16+); iOS 14/15.0 không có Telex đơn giản.
// Biến thể không có ignore trên iOS 15+ cũng gọi qua đây. Khi compositionDisabled đang bật (iOS cần chuỗi phím gốc,
// vd lúc khôi phục) thì không được sửa. Cũng ở đây: giữ các từ trước khi khôi phục từ cuối (xem gBTKeepSpaces), bắt chuỗi phím lúc xoá (xem gBTDeleteKeys).
%group BTConvert
%hook TIKeyboardInputManager_vi

- (NSString *)internalStringToExternal:(NSString *)internal ignoreCompositionDisabled:(BOOL)ignore {
	if (gBTDeleting && !gBTDeleteKeys)
		gBTDeleteKeys = [internal copy];
	if (gBTKeepSpaces && !ignore && internal.length) {
		NSUInteger start = BTIndexAfterSpaces(internal, gBTKeepSpaces);
		if (start == NSNotFound)
			start = internal.length;
		NSString *keep = [internal substringToIndex:start];
		if (gBTSimpleTelex && [self vietnameseType] == 0)
			keep = BTSimpleTelexKeys(keep);
		return [%orig(keep, YES) stringByAppendingString:[internal substringFromIndex:start]];
	}
	if (internal.length && gBTEnabled && gBTSimpleTelex && [self vietnameseType] == 0
		&& (ignore || ![self compositionDisabled]))
		return %orig(BTSimpleTelexKeys(internal), ignore);
	return %orig;
}

%end
%end

%ctor {
	// Nạp cài đặt trước (file nhỏ) để log khởi động biết công tắc Ghi log chẩn đoán.
	BTLoadPrefs();
	BTLogf(@"loaded into %@ (pid %d), %@", NSProcessInfo.processInfo.processName, getpid(),
		NSProcessInfo.processInfo.operatingSystemVersionString);

	// Bundle tiếng Việt bình thường chỉ được nạp khi người dùng chuyển sang bàn phím tiếng Việt.
	// Nạp sẵn để hook ngay; Unikey chỉ khởi tạo khi input manager thật sự được tạo nên gần như không tốn gì.
	dlopen("/System/Library/TextInput/TextInput_vi.bundle/TextInput_vi", RTLD_NOW);
	// Cần addInput: và một hàm dựng lại chuỗi phím (decomposeTelex: đến iOS 26, decomposeString: từ iOS 27): thiếu addInput: thì không phân biệt được phím vừa bấm,
	// sửa decomposeTelex: một mình sẽ gây lỗi "w" -> "ww". Thiếu thì bỏ qua, giữ nguyên bàn phím gốc.
	Class cls = objc_getClass("TIKeyboardInputManager_vi");
	BOOL hasDecomposeTelex = class_getInstanceMethod(cls, @selector(decomposeTelex:)) != NULL;
	BOOL hasDecomposeString = class_getInstanceMethod(cls, @selector(decomposeString:))
		&& class_getInstanceMethod(cls, @selector(vietnameseType));
	if (!cls || (!hasDecomposeTelex && !hasDecomposeString)
		|| !class_getInstanceMethod(cls, @selector(addInput:flags:point:firstDelete:))) {
		BTLogf(@"không tìm thấy TIKeyboardInputManager_vi, decomposeTelex:/decomposeString: hoặc addInput:…, chưa hook (dlerror: %s)", dlerror());
		return;
	}

	gBTHasIgnoreVariant = class_getInstanceMethod(cls, @selector(internalStringToExternal:ignoreCompositionDisabled:)) != NULL;
	// MSHookIvar không báo lỗi khi thiếu ivar nên kiểm tra trước; chỉ tin ivar đúng kiểu BOOL ("B" hoặc "c").
	Ivar ivar = class_getInstanceVariable(cls, "m_compositionDisabled");
	const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
	BOOL ivarOK = type && (strcmp(type, "B") == 0 || strcmp(type, "c") == 0);
	gBTHasCompositionIvar = !gBTHasIgnoreVariant && ivarOK;

	BOOL hasCompositionFlag = class_getInstanceMethod(cls, @selector(compositionDisabled))
		&& class_getInstanceMethod(cls, @selector(setCompositionDisabled:));
	BOOL hasConvert = class_getInstanceMethod(cls, @selector(internalStringToExternal:))
		&& class_getInstanceMethod(cls, @selector(externalStringToInternal:))
		&& class_getInstanceMethod(cls, @selector(internalIndexToExternal:))
		&& class_getInstanceMethod(cls, @selector(externalIndexToInternal:));
	gBTRestoreViaIvar = !hasCompositionFlag && ivarOK && hasConvert;
	if (@available(iOS 15.0, *))
		gBTCanRestore = (hasCompositionFlag || gBTRestoreViaIvar) && class_getInstanceMethod(cls, @selector(inputString));
	BOOL canSimpleTelex = gBTHasIgnoreVariant && hasCompositionFlag
		&& class_getInstanceMethod(cls, @selector(vietnameseType));

	CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, BTPrefsChanged,
		CFSTR(BT_PREFS_CHANGED), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);

	if (gBTCanRestore)
		dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
			BTLoadSyllables();
		});

	%init;
	if (hasDecomposeTelex)
		%init(BTDecomposeTelex);
	else
		%init(BTDecomposeString);
	if (canSimpleTelex) {
		gBTCanKeepWords = YES;
		gBTCanDeleteEscaped = class_getInstanceMethod(cls, @selector(inputIndex)) != NULL;
		%init(BTConvert);
	}
	if (gBTCanRestore && gBTRestoreViaIvar)
		%init(BTIvarRestore);

	BTLogf(@"hooks installed (decompose=%@, canRestore=%d, restoreViaIvar=%d, canSimpleTelex=%d, canDeleteEscaped=%d)",
		hasDecomposeTelex ? @"decomposeTelex:" : @"decomposeString:", gBTCanRestore, gBTRestoreViaIvar, canSimpleTelex, gBTCanDeleteEscaped);
}
