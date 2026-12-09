# Boi Potro visual verification

final result: passed

I compared Home and guest Account from the installed demo APK with the approved reference screens. The source PNGs are 1236 × 2640 pixels. The Android captures are 1080 × 2400 pixels at 420 dpi. The comparison images use equal 380-pixel widths and preserve each screen’s aspect ratio. Android owns the status and navigation bars.

- **Home** uses the cobalt book mark, white background, pale lime feature and supplied art. The book title, author, price and details link come from the published catalogue. The taller Android screen also reveals the start of Popular books. The initial capture showed a delayed Monsoon cover. The final capture shows the resized thumbnail loaded beside its title. [Home comparison](artifacts/qa/home-comparison.png)
- **Account** uses the approved photo with the fanned pages visible at the edge of the rounded white sheet. I verified that the photo packed into the APK is byte-for-byte identical to the supplied file. The label supports administrator username sign-in, and the form uses authenticated accounts. [Account comparison](artifacts/qa/login-comparison.png)
- **Typography and navigation** use bold sans-serif headings, Bangla fallback text and labelled controls. I checked Home and guest login on the Android emulator at approximately 329 dp width and 135 percent system font scale. The login button remained reachable and Flutter reported no layout overflow.
- **Reader** uses serif text on the paper theme. After force-stopping and relaunching the final APK, My Library reopened the purchased story on page 2 of 3. [Resumed reader](artifacts/qa/reader-resumed.png)

The device checks covered Android accessibility labels and text scaling. A full TalkBack pass remains open.
