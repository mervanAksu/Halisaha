import { GrantOwnerForm } from '@/components/grant-owner-form';
import { PageHeader } from '@/components/page-header';
import { requireAdmin } from '@/lib/context';

export default async function AdminOwnersPage() {
  await requireAdmin();
  return (
    <>
      <PageHeader title="İşletmeci Ekle" subtitle="Yeni bir halı saha işletmesini sisteme almak" />
      <GrantOwnerForm />
      <section className="panel-card mt-6 max-w-2xl space-y-3 text-sm" aria-labelledby="steps">
        <h2 id="steps" className="text-[17px] font-semibold text-primary">Adımlar</h2>
        <ol className="list-decimal space-y-2 pl-5">
          <li>
            Supabase panelinde <strong>Authentication → Users → Add user</strong> ile işletmecinin e-postasını ve geçici
            bir şifre gir, &quot;Auto confirm&quot; işaretli olsun. Şifreyi işletmeciye güvenli bir yoldan ilet.
          </li>
          <li>Bu sayfada aynı e-postayı girip yetki ver.</li>
          <li>
            İşletmeci panele (veya mobil uygulamada &quot;Sahamı yöneteceğim&quot;) bu e-posta ve şifreyle girer, tesisini,
            sahalarını ve çalışma saatlerini ekler. Kaporayı şimdilik 0 bırakır.
          </li>
          <li>
            <strong>Saha Onayları</strong> sayfasında tesisi onayla. Pilot için &quot;90 gün Pro&quot; ver.
          </li>
          <li>İşletmeciden Güvenlik sayfasından iki adımlı doğrulamayı açmasını iste.</li>
        </ol>
      </section>
    </>
  );
}
