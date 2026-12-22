using from 'com.sap.cds/cds-feature-notifications';
using {sap.cds.notifications as my} from 'com.sap.cds/cds-feature-notifications';

namespace sap.capire.bookshop.notifications;

@odata
service NotificationService {

  /**
   * Read-only view on the notification history (requires `storeNotifications: true`).
   *
   * SECURITY: The underlying tables contain personal data (recipient, property values)
   * and drive the cooldown check. Never expose them unrestricted or writable — anyone
   * who can write could forge history (suppressing alerts via cooldown) or delete it
   * (causing duplicate notifications), and anyone who can read could list all recipients.
   *
   * - `@readonly` rejects CREATE/UPDATE/DELETE (the plugin itself writes via the
   *   persistence service on the db entities and does not need this projection).
   * - `@restrict` limits READ to the `admin` role.
   *
   * The restriction is deliberately set per entity and NOT as `@requires` on the service:
   * the events below are emitted in the context of ordinary users (e.g. BookOrdered is
   * emitted for the buyer in CatalogServiceHandler), who must not need the `admin` role.
   *
   * The composition children (`properties`, `targetParameters`) are auto-exposed by the
   * compiler; they are only reachable via navigation and are authorized through this entity.
   *
   * Note: with `cds.security.authentication.mode: model-relaxed` (the default as of
   * CAP Java 5 according to the migration guide), anything without @requires/@restrict
   * is publicly reachable.
   */
  @readonly
  @restrict: [{ grant: 'READ', to: 'admin' }]
  entity StoredNotifications as projection on my.Notifications;

  /**
   * Example 1: Manual notification with i18n, HTML email, delivery channels,
   * semantic object navigation, and customizable template.
   */
  @description : '{i18n>BOOK_ORDERED_DESCRIPTION}'
  @notification: {
    customizable: true,
    template: {
      title        : '{i18n>BOOK_ORDERED_TEMPLATE_SENSITIVE}',
      publicTitle  : '{i18n>BOOK_ORDERED_TEMPLATE_PUBLIC}',
      subtitle     : '{i18n>BOOK_ORDERED_SUBTITLE}',
      groupedTitle : '{i18n>BOOK_ORDERED_TEMPLATE_GROUPED}',
      email: {
        subject: '{i18n>BOOK_ORDERED_EMAIL_SUBJECT}',
        html   : 'email-templates/book-ordered.html',
      },
    },
    deliveryChannels: [
      {
        channel           : #Mail,
        enabled           : true,
        defaultPreference : true,
      },
      {
        channel           : #Web,
        enabled           : true,
        defaultPreference : true,
      }
    ],
    priority: #HIGH,
  }
  @Common.SemanticObject      : 'Books'
  @Common.SemanticObjectAction: 'display'
  event BookOrdered {
    recipients : String;
    key bookId : UUID;
    bookTitle  : String;
    quantity   : Integer;
    buyer      : String;
  }

  /**
   * Example 2: Low stock alert with dynamic priority using contains() function.
   * Demonstrates array of recipients — multiple emails/UUIDs in a single notification.
   * The plugin auto-detects whether each value is an email or a UUID.
   *
   * With cooldown: 3:
   * Once the stock drops below the threshold for low stock, the LowStockAlert notification is sent and recorded.
   * When the book is ordered again (and the stock is lowered with this to an even lower number),
   * the plugin finds a recent record for the same recipient + type + bookId and skips it.
   * This repeats until 3 days have passed; only after the cooldown period will that notification type
   * for that book be sent to that recipient again.
   *
   * Without cooldown: On every stock update that drops below the threshold for low stock, a LowStockAlert is sent.
   */
  @notification: {
    cooldown: 3,  // Minimum 3 days between same notifications for the same recipient and book
    template: {
      title         : 'Low stock alert for "{{bookTitle}}"',
      publicTitle   : 'Low stock alert',
      subtitle      : 'Remaining stock: {{stock}}',
      groupedTitle  : '{{count}} low stock alerts',
    },
    deliveryChannels: [
      { channel: #Mail, enabled: true, defaultPreference: true }
    ],
    priority: (contains(bookTitle, 'Heights') ? 'HIGH' : (stock < 5 ? 'HIGH' : 'MEDIUM')),
  }
  event LowStockAlert {
    recipients : array of String;  // Case 2: multiple recipients (emails or UUIDs)
    key bookId : UUID;
    bookTitle  : String;
    stock      : Integer;
  }

  /**
   * Example 3: Stock replenished notification, triggered via bound action.
   * See admin-service.cds — demonstrates @notifications annotation with
   * bound action trigger (restock).
   */
  @notification: {
    template: {
      title         : 'Stock replenished for "{{bookTitle}}"',
      publicTitle   : 'Stock replenished',
      subtitle      : 'New stock level: {{newStock}}',
      groupedTitle  : '{{count}} stock replenishments',
    },
    priority: #MEDIUM,
  }
  event StockReplenished {
    recipients : String;
    bookTitle  : String;
    newStock   : Integer;
  }
}
